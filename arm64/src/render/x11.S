// Translated from src/render/x11.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/x11.asm - Raw X11 Wire Protocol Client (Unix Domain Socket)
// Zero libX11, zero libxcb, zero libc. Pure x86-64 NASM Assembly.

.section .rodata, "a", %progbits
.balign 4
env_display:
    .ascii "DISPLAY="
    .byte 0
env_xauth:
    .ascii "XAUTHORITY="
    .byte 0
env_home:
    .ascii "HOME="
    .byte 0
env_tmpdir:
    .ascii "TMPDIR="
    .byte 0
x11_sock_prefix:
    .ascii "/tmp/.X11-unix/X"
    .byte 0
xauth_suffix:
    .ascii "/.Xauthority"
    .byte 0
mit_cookie_name:
    .ascii "MIT-MAGIC-COOKIE-1"
    .byte 0
atom_wm_protocols:
    .ascii "WM_PROTOCOLS"
atom_wm_delete:
    .ascii "WM_DELETE_WINDOW"
default_title:
    .ascii "Assemblium"

.section .text, "ax", %progbits
.balign 16

.global x11_connect
.global x11_set_title
.global x11_present
.global x11_poll_event
.global x11_close

// ============================================================================
// Internal helper: x11_intern_atom(rdi=x11_ptr, rsi=name_ptr, rdx=name_len) -> eax = atom (0 on err)
// ============================================================================
x11_intern_atom:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #128    // [rsp..rsp+63]=req, [rsp+64..rsp+95]=reply

    mov x19, x0    // x11_ptr
    mov x21, x1    // name_ptr
    mov x22, x2    // name_len
    cmp x22, #48
    b.hi x11_intern_atom.err

// Zero request buffer
    mov x0, x28
    mov w1, #64
    call mem_zero

// padded = (name_len + 3) & ~3
    add x8, x22, #3
    and x8, x8, #0xfffffffffffffffc
    add x3, x8, #8    // total bytes
    mov x2, x3
    lsr x2, x2, #2    // dwords

    mov w14, #16    // InternAtom opcode
    strb w14, [x28]
    strb wzr, [x28, #1]    // only_if_exists = False
    strh w2, [x28, #2]    // req len in dwords
    strh w22, [x28, #4]    // name_len

    str x3, [x28, #-8]!
    add x0, x28, #16    // rsp + 8 (adjusted for push)
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x2, [x28], #8    // total req bytes

    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x28
    call sys_write_all
    cmp x8, #0
    b.mi x11_intern_atom.err

// Read 32-byte reply
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    add x1, x28, #64
    mov w2, #32
    call sys_read_full
    cmp x8, #32
    b.ne x11_intern_atom.err
    ldrb w14, [x28, #64]    // Reply type == 1
    cmp w14, #1
    b.ne x11_intern_atom.err
    ldr w8, [x28, #72]    // atom
    add x28, x28, #128
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
x11_intern_atom.err:
    mov w8, #0
    add x28, x28, #128
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// x11_connect(rdi=x11_ptr, rsi=width, rdx=height, rcx=envp) -> rax (0 ok, -1 err)
// ============================================================================
// Stack frame (rbp-based; rbx, r12..r15 at [rbp-8..rbp-40]):

x11_connect:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #4096    // sub rsp, XC_FRAME_SZ
    sub x28, x28, #664

    str x0, [x20, #-48]    // mov [rbp - XC_X11], rdi
    str w1, [x20, #-52]    // mov [rbp - XC_WIDTH], esi
    str w2, [x20, #-56]    // mov [rbp - XC_HEIGHT], edx
    str x3, [x20, #-64]    // mov [rbp - XC_ENVP], rcx

// Zero X11State and set FD = -1
    str x1, [x28, #-8]!
    mov w1, #96    // mov rsi, X11_SIZE
    call mem_zero
    ldr x1, [x28], #8
    ldr x19, [x20, #-48]    // mov rbx, [rbp - XC_X11]
    mov w14, #-1    // mov dword [rbx + X11_FD], -1
    str w14, [x19]
    ldr w8, [x20, #-52]    // mov eax, [rbp - XC_WIDTH]
    str w8, [x19, #44]    // mov [rbx + X11_WIDTH], eax
    ldr w8, [x20, #-56]    // mov eax, [rbp - XC_HEIGHT]
    str w8, [x19, #48]    // mov [rbx + X11_HEIGHT], eax

    mov w8, #0
    str x8, [x20, #-72]    // mov [rbp - XC_DISP_ENV], rax
    str x8, [x20, #-80]    // mov [rbp - XC_XAUTH_ENV], rax
    str x8, [x20, #-88]    // mov [rbp - XC_HOME_ENV], rax
    str x8, [x20, #-184]    // mov [rbp - XC_TMP_ENV], rax
    str wzr, [x20, #-112]    // mov dword [rbp - XC_AUTH_DLEN], 0

// 1. Scan envp for DISPLAY=, XAUTHORITY=, HOME=, TMPDIR=
    ldr x21, [x20, #-64]    // mov r12, [rbp - XC_ENVP]
    cbz x21, x11_connect.env_done
x11_connect.env_loop:
    ldr x22, [x21]
    cbz x22, x11_connect.env_done

    mov x0, x22
    adrp x1, env_display
    add x1, x1, :lo12:env_display
    mov w2, #8
    call str_ncmp
    cbnz x8, x11_connect.chk_xauth_env
    add x8, x22, #8
    str x8, [x20, #-72]    // mov [rbp - XC_DISP_ENV], rax
    b x11_connect.env_next

x11_connect.chk_xauth_env:
    mov x0, x22
    adrp x1, env_xauth
    add x1, x1, :lo12:env_xauth
    mov w2, #11
    call str_ncmp
    cbnz x8, x11_connect.chk_home_env
    add x8, x22, #11
    str x8, [x20, #-80]    // mov [rbp - XC_XAUTH_ENV], rax
    b x11_connect.env_next

x11_connect.chk_home_env:
    mov x0, x22
    adrp x1, env_home
    add x1, x1, :lo12:env_home
    mov w2, #5
    call str_ncmp
    cbnz x8, x11_connect.chk_tmp_env
    add x8, x22, #5
    str x8, [x20, #-88]    // mov [rbp - XC_HOME_ENV], rax
    b x11_connect.env_next

x11_connect.chk_tmp_env:
    mov x0, x22
    adrp x1, env_tmpdir
    add x1, x1, :lo12:env_tmpdir
    mov w2, #7
    call str_ncmp
    cbnz x8, x11_connect.env_next
    add x8, x22, #7
    str x8, [x20, #-184]    // mov [rbp - XC_TMP_ENV], rax

x11_connect.env_next:
    add x21, x21, #8
    b x11_connect.env_loop
x11_connect.env_done:

// 2. Parse display number from DISPLAY (default "0")
    mov w14, #48    // mov byte [rbp - XC_DISP_NUM], '0'
    strb w14, [x20, #-104]
    strb wzr, [x20, #-103]    // mov byte [rbp - XC_DISP_NUM + 1], 0
    mov w14, #1    // mov dword [rbp - XC_DISP_NLEN], 1
    str w14, [x20, #-108]

    ldr x21, [x20, #-72]    // mov r12, [rbp - XC_DISP_ENV]
    cbz x21, x11_connect.disp_parsed
// Find ':'
x11_connect.find_colon:
    ldrb w8, [x21]
    and w14, w8, #0xff
    cbz w14, x11_connect.disp_parsed
    and w14, w8, #0xff
    cmp w14, #58
    b.eq x11_connect.got_colon
    add x21, x21, #1
    b x11_connect.find_colon
x11_connect.got_colon:
    add x21, x21, #1
// Copy digits up to '.' or NUL (max 10 digits)
    mov w3, #0
    sub x22, x20, #104    // lea r13, [rbp - XC_DISP_NUM]
x11_connect.copy_dnum:
    cmp w3, #10
    b.hs x11_connect.dnum_end
    ldrb w8, [x21, x3]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo x11_connect.dnum_end
    and w14, w8, #0xff
    cmp w14, #57
    b.hi x11_connect.dnum_end
    strb w8, [x22, x3]
    add w3, w3, #1
    b x11_connect.copy_dnum
x11_connect.dnum_end:
    cbz w3, x11_connect.disp_parsed
    strb wzr, [x22, x3]
    str w3, [x20, #-108]    // mov [rbp - XC_DISP_NLEN], ecx
x11_connect.disp_parsed:

// 3. Try loading MIT-MAGIC-COOKIE-1 from $XAUTHORITY or $HOME/.Xauthority
    ldr x21, [x20, #-80]    // mov r12, [rbp - XC_XAUTH_ENV]
    cbnz x21, x11_connect.open_xauth
    ldr x22, [x20, #-88]    // mov r13, [rbp - XC_HOME_ENV]
    cbz x22, x11_connect.xauth_done
// Build "$HOME/.Xauthority" in XC_PATHBUF
    mov x0, x22
    call str_len
    cmp x8, #230
    b.hi x11_connect.xauth_done
    mov x23, x8
    sub x0, x20, #560    // lea rdi, [rbp - XC_PATHBUF]
    mov x1, x22
    mov x2, x23
    call mem_copy
    sub x0, x20, #560    // lea rdi, [rbp - XC_PATHBUF]
    add x0, x0, x23
    adrp x1, xauth_suffix
    add x1, x1, :lo12:xauth_suffix
    mov w2, #13    // includes NUL
    call mem_copy
    sub x21, x20, #560    // lea r12, [rbp - XC_PATHBUF]

x11_connect.open_xauth:
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x21
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi x11_connect.xauth_done
    mov x21, x8    // xauth fd
    mov x0, x21
    sub x1, x20, #4096    // lea rsi, [rbp - XC_XAUTHBUF]
    sub x1, x1, #688
    mov w2, #4096
    call sys_read
    mov x22, x8    // bytes read
    mov x0, x21
    call sys_close
    cmp x22, #0
    b.le x11_connect.xauth_done

// Parse Xauthority records: family(be16), addr(be16+bytes), num(be16+bytes),
//                           name(be16+bytes), data(be16+bytes)
    sub x23, x20, #4096    // lea r14, [rbp - XC_XAUTHBUF]
    sub x23, x23, #688
    mov w24, #0    // pos
x11_connect.xa_loop:
    add x8, x24, #2
    cmp x8, x22
    b.hi x11_connect.xauth_done
    ldrh w8, [x23, x24]
    rev16 w12, w8    // family (be16)
    bfi x8, x12, #0, #16
    mov w4, w8    // r8d = family
    add x24, x24, #2

// addr
    add x8, x24, #2
    cmp x8, x22
    b.hi x11_connect.xauth_done
    ldrh w8, [x23, x24]
    rev16 w12, w8
    bfi x8, x12, #0, #16
    add x24, x24, #2
    add x24, x24, x8    // skip addr
    cmp x24, x22
    b.hi x11_connect.xauth_done

// num
    add x8, x24, #2
    cmp x8, x22
    b.hi x11_connect.xauth_done
    ldrh w8, [x23, x24]
    rev16 w12, w8
    bfi x8, x12, #0, #16
    add x24, x24, #2
    add x5, x23, x24    // num_ptr
    mov x9, x8    // num_len
    add x24, x24, x8
    cmp x24, x22
    b.hi x11_connect.xauth_done

// name
    add x8, x24, #2
    cmp x8, x22
    b.hi x11_connect.xauth_done
    ldrh w8, [x23, x24]
    rev16 w12, w8
    bfi x8, x12, #0, #16
    add x24, x24, #2
    add x10, x23, x24    // name_ptr
    mov x3, x8    // name_len
    add x24, x24, x8
    cmp x24, x22
    b.hi x11_connect.xauth_done

// data
    add x8, x24, #2
    cmp x8, x22
    b.hi x11_connect.xauth_done
    ldrh w8, [x23, x24]
    rev16 w12, w8
    bfi x8, x12, #0, #16
    add x24, x24, #2
    add x2, x23, x24    // data_ptr
    mov x1, x8    // data_len
    add x24, x24, x8
    cmp x24, x22
    b.hi x11_connect.xauth_done

// Check name == "MIT-MAGIC-COOKIE-1" (len 18) and data_len <= 64
    cmp x3, #18
    b.ne x11_connect.xa_loop
    cmp x1, #64
    b.hi x11_connect.xa_loop
    stp x2, x1, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x10
    adrp x1, mit_cookie_name
    add x1, x1, :lo12:mit_cookie_name
    mov w2, #18
    call str_ncmp
    ldp x9, x5, [x28], #16
    ldp x4, x2, [x28], #16
    ldr x1, [x28], #8
    cbnz x8, x11_connect.xa_loop

// Match display number: accept if num_len==0 or family==0xFFFF or num==disp_num
    cbz x9, x11_connect.xa_match
    mov w13, #65535
    cmp w4, w13
    b.eq x11_connect.xa_match
    ldr w8, [x20, #-108]    // mov eax, [rbp - XC_DISP_NLEN]
    cmp x9, x8
    b.ne x11_connect.xa_loop
    stp x2, x1, [x28, #-16]!
    mov x0, x5
    sub x1, x20, #104    // lea rsi, [rbp - XC_DISP_NUM]
    mov x2, x9
    call str_ncmp
    ldp x2, x1, [x28], #16
    cbnz x8, x11_connect.xa_loop

x11_connect.xa_match:
    str w1, [x20, #-112]    // mov [rbp - XC_AUTH_DLEN], esi
    sub x0, x20, #176    // lea rdi, [rbp - XC_AUTH_DATA]
    mov x3, x1
    mov x1, x2
    mov x2, x3
    call mem_copy
x11_connect.xauth_done:

// 4. Connect AF_UNIX socket to /tmp/.X11-unix/X<disp_num>
    mov w0, #1    // mov edi, AF_UNIX
    mov w1, #1    // mov esi, SOCK_STREAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi x11_connect.fail
    str w8, [x19]    // mov [rbx + X11_FD], eax

    sub x0, x20, #304    // lea rdi, [rbp - XC_SOCKADDR]
    mov w1, #112
    call mem_zero
    mov w14, #1    // mov word [rbp - XC_SOCKADDR], AF_UNIX
    sub x16, x20, #304
    strh w14, [x16]
    sub x0, x20, #302    // lea rdi, [rbp - XC_SOCKADDR + 2]
    adrp x1, x11_sock_prefix
    add x1, x1, :lo12:x11_sock_prefix
    mov w2, #16    // "/tmp/.X11-unix/X"
    call mem_copy
    sub x0, x20, #286    // lea rdi, [rbp - XC_SOCKADDR + 2 + 16]
    sub x1, x20, #104    // lea rsi, [rbp - XC_DISP_NUM]
    ldr w2, [x20, #-108]    // mov edx, [rbp - XC_DISP_NLEN]
    add w2, w2, #1    // include NUL
    call mem_copy

    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    sub x1, x20, #304    // lea rsi, [rbp - XC_SOCKADDR]
    ldr w2, [x20, #-108]    // mov edx, [rbp - XC_DISP_NLEN]
    add w2, w2, #19
    call sys_connect
    cmp x8, #0
    b.pl x11_connect.connected

// Not there: try $TMPDIR/.X11-unix/X<disp_num>. Termux has no /tmp, and its X
// servers (Termux:X11, Xvfb, Xvnc) keep their sockets in $PREFIX/tmp.
    ldr x21, [x20, #-184]    // mov r12, [rbp - XC_TMP_ENV]
    cbz x21, x11_connect.fail
    mov x0, x21
    call str_len
    cmp x8, #80    // 80 + 12 + 10 digits + NUL fits sun_path (108)
    b.hi x11_connect.fail
    mov x23, x8
    sub x0, x20, #302    // lea rdi, [rbp - XC_SOCKADDR + 2]
    mov x1, x21
    mov x2, x23
    call mem_copy
    sub x0, x20, #302    // lea rdi, [rbp - XC_SOCKADDR + 2]
    add x0, x0, x23
    adrp x1, x11_sock_prefix+4    // "/.X11-unix/X"
    add x1, x1, :lo12:x11_sock_prefix+4
    mov w2, #12
    call mem_copy
    sub x0, x20, #290    // lea rdi, [rbp - XC_SOCKADDR + 2 + 12]
    add x0, x0, x23
    sub x1, x20, #104    // lea rsi, [rbp - XC_DISP_NUM]
    ldr w2, [x20, #-108]    // mov edx, [rbp - XC_DISP_NLEN]
    add w2, w2, #1    // include NUL
    call mem_copy
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    sub x1, x20, #304    // lea rsi, [rbp - XC_SOCKADDR]
    ldr w2, [x20, #-108]    // mov edx, [rbp - XC_DISP_NLEN]
    add x2, x2, x23
    add x2, x2, #15
    call sys_connect
    cmp x8, #0
    b.mi x11_connect.fail
x11_connect.connected:

// 5. Send X11 connection setup request
    sub x0, x20, #688    // lea rdi, [rbp - XC_REQBUF]
    mov w1, #128
    call mem_zero

    sub x21, x20, #688    // lea r12, [rbp - XC_REQBUF]
    mov w14, #108    // LSB-first
    strb w14, [x21]
    strb wzr, [x21, #1]
    mov w14, #11    // protocol major 11
    strh w14, [x21, #2]
    strh wzr, [x21, #4]    // protocol minor 0

    ldr w22, [x20, #-112]    // mov r13d, [rbp - XC_AUTH_DLEN]
    cbz w22, x11_connect.no_auth_req
    mov w14, #18    // auth_name_len
    strh w14, [x21, #6]
    strh w22, [x21, #8]    // auth_data_len
// Copy "MIT-MAGIC-COOKIE-1" (padded to 20 bytes)
    add x0, x21, #12
    adrp x1, mit_cookie_name
    add x1, x1, :lo12:mit_cookie_name
    mov w2, #18
    call mem_copy
// Copy auth data at offset 12 + 20 = 32
    add x0, x21, #32
    sub x1, x20, #176    // lea rsi, [rbp - XC_AUTH_DATA]
    mov w2, w22
    call mem_copy
// Total bytes = 32 + ((r13d + 3) & ~3)
    add x2, x22, #3
    and x2, x2, #0xfffffffffffffffc
    add x2, x2, #32
    b x11_connect.send_setup
x11_connect.no_auth_req:
    mov w2, #12
x11_connect.send_setup:
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    call sys_write_all
    cmp x8, #0
    b.mi x11_connect.fail

// 6. Read 8-byte setup reply header
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    sub x1, x20, #688    // lea rsi, [rbp - XC_REQBUF]
    mov w2, #8
    call sys_read_full
    cmp x8, #8
    b.ne x11_connect.fail
    sub x16, x20, #688    // cmp byte [rbp - XC_REQBUF], 1  ; status == Success (1)
    ldrb w14, [x16]
    cmp w14, #1
    b.ne x11_connect.fail

    sub x16, x20, #682    // movzx r13d, word [rbp - XC_REQBUF + 6]  ; additional_words
    ldrh w22, [x16]
    lsl x22, x22, #2    // add_bytes = additional_words * 4
    cmp x22, #64
    b.lo x11_connect.fail
// Allocate temp buffer for setup body
    mov x23, x22
    add x23, x23, #4095
    and x23, x23, #0xfffffffffffff000
    mov x0, x23
    call mem_alloc_pages
    cbz x8, x11_connect.fail
    mov x21, x8    // setup_body ptr

    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    mov x2, x22
    call sys_read_full
    cmp x8, x22
    b.ne x11_connect.fail_free_setup

// Parse setup body
    ldr w8, [x21, #4]
    str w8, [x19, #16]    // mov [rbx + X11_RES_BASE], eax
    ldr w8, [x21, #8]
    str w8, [x19, #20]    // mov [rbx + X11_RES_MASK], eax
    ldrh w8, [x21, #18]
    str w8, [x19, #24]    // mov [rbx + X11_MAX_REQ_LEN], eax
    ldrb w8, [x21, #26]
    str w8, [x19, #52]    // mov [rbx + X11_MIN_KEYCODE], eax
    ldrb w8, [x21, #27]
    str w8, [x19, #56]    // mov [rbx + X11_MAX_KEYCODE], eax

// Locate Screen 0: 32 + pad4(vendor_len) + num_formats * 8
    ldrh w8, [x21, #16]    // vendor_len
    add w8, w8, #3
    and w8, w8, #0xfffffffc
    ldrb w3, [x21, #21]    // num_formats
    lsl w3, w3, #3
    add x8, x8, x3
    add x8, x8, #32
    add x3, x8, #40
    cmp x3, x22
    b.hi x11_connect.fail_free_setup

    ldr w2, [x21, x8]    // root window
    str w2, [x19, #4]    // mov [rbx + X11_ROOT_WIN], edx
    add x16, x21, x8    // root visual
    ldr w2, [x16, #32]
    str w2, [x19, #32]    // mov [rbx + X11_ROOT_VISUAL], edx
    add x16, x21, x8    // root depth
    ldrb w2, [x16, #38]
    str w2, [x19, #28]    // mov [rbx + X11_ROOT_DEPTH], edx

// Free setup body
    mov x0, x21
    mov x1, x23
    call mem_free_pages

// 7. GetKeyboardMapping (opcode 101)
    sub x21, x20, #688    // lea r12, [rbp - XC_REQBUF]
    mov w14, #101
    strb w14, [x21]
    strb wzr, [x21, #1]
    mov w14, #2    // 8 bytes = 2 dwords
    strh w14, [x21, #2]
    ldr w8, [x19, #52]    // mov eax, [rbx + X11_MIN_KEYCODE]
    strb w8, [x21, #4]
    ldr w3, [x19, #56]    // mov ecx, [rbx + X11_MAX_KEYCODE]
    sub w3, w3, w8
    add w3, w3, #1    // count = max - min + 1
    strb w3, [x21, #5]
    strh wzr, [x21, #6]

    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    mov w2, #8
    call sys_write_all
    cmp x8, #0
    b.mi x11_connect.fail

// Read 32-byte GetKeyboardMapping reply header
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    mov w2, #32
    call sys_read_full
    cmp x8, #32
    b.ne x11_connect.fail
    ldrb w14, [x21]
    cmp w14, #1
    b.ne x11_connect.fail
    ldrb w8, [x21, #1]    // keysyms_per_keycode
    str w8, [x19, #60]    // mov [rbx + X11_KEYSYMS_PER_CODE], eax
    ldr w22, [x21, #4]    // reply_words
    lsl x22, x22, #2    // keymap_bytes
    cbz x22, x11_connect.skip_keymap
    mov x23, x22
    add x23, x23, #4095
    and x23, x23, #0xfffffffffffff000
    mov x0, x23
    call mem_alloc_pages
    cbz x8, x11_connect.fail
    str x8, [x19, #64]    // mov [rbx + X11_KEYMAP_PTR], rax
    str x23, [x19, #72]    // mov [rbx + X11_KEYMAP_SIZE], r14
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x8
    mov x2, x22
    call sys_read_full
    cmp x8, x22
    b.ne x11_connect.fail
x11_connect.skip_keymap:

// 8. Intern WM_PROTOCOLS & WM_DELETE_WINDOW
    mov x0, x19
    adrp x1, atom_wm_protocols
    add x1, x1, :lo12:atom_wm_protocols
    mov w2, #12
    call x11_intern_atom
    str w8, [x19, #36]    // mov [rbx + X11_WM_PROTOCOLS], eax

    mov x0, x19
    adrp x1, atom_wm_delete
    add x1, x1, :lo12:atom_wm_delete
    mov w2, #16
    call x11_intern_atom
    str w8, [x19, #40]    // mov [rbx + X11_WM_DELETE_WIN], eax

// 9. CreateWindow (opcode 1)
    ldr w8, [x19, #16]    // mov eax, [rbx + X11_RES_BASE]
    orr w8, w8, #0x1
    str w8, [x19, #8]    // mov [rbx + X11_WIN_ID], eax

    sub x21, x20, #688    // lea r12, [rbp - XC_REQBUF]
    mov x0, x21
    mov w1, #40
    call mem_zero
    mov w14, #1    // CreateWindow
    strb w14, [x21]
    strb wzr, [x21, #1]    // CopyFromParent depth
    mov w14, #10    // 40 bytes = 10 dwords
    strh w14, [x21, #2]
    ldr w8, [x19, #8]    // mov eax, [rbx + X11_WIN_ID]
    str w8, [x21, #4]
    ldr w8, [x19, #4]    // mov eax, [rbx + X11_ROOT_WIN]
    str w8, [x21, #8]
    strh wzr, [x21, #12]    // x
    strh wzr, [x21, #14]    // y
    ldr w8, [x19, #44]    // mov eax, [rbx + X11_WIDTH]
    strh w8, [x21, #16]
    ldr w8, [x19, #48]    // mov eax, [rbx + X11_HEIGHT]
    strh w8, [x21, #18]
    strh wzr, [x21, #20]    // border_width
    mov w14, #1    // InputOutput
    strh w14, [x21, #22]
    str wzr, [x21, #24]    // CopyFromParent visual
    mov w14, #2050    // CWBackPixel(0x2) | CWEventMask(0x800)
    str w14, [x21, #28]
    movz w14, #0x242b    // back_pixel
    movk w14, #0x1e, lsl #16
    str w14, [x21, #32]
// EventMask: KeyPress(1) | ButtonPress(4) | PointerMotion(0x40) | Exposure(0x8000) | StructureNotify(0x20000)
    movz w14, #0x8045
    movk w14, #0x2, lsl #16
    str w14, [x21, #36]

    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    mov w2, #40
    call sys_write_all
    cmp x8, #0
    b.mi x11_connect.fail

// 10. Set WM_PROTOCOLS = [WM_DELETE_WINDOW] via ChangeProperty (opcode 18)
    // cmp dword [rbx + X11_WM_PROTOCOLS], 0
    ldr w14, [x19, #36]
    cbz w14, x11_connect.skip_wm_proto
    // cmp dword [rbx + X11_WM_DELETE_WIN], 0
    ldr w14, [x19, #40]
    cbz w14, x11_connect.skip_wm_proto
    mov w14, #18    // ChangeProperty
    strb w14, [x21]
    strb wzr, [x21, #1]    // Replace
    mov w14, #7    // 28 bytes = 7 dwords
    strh w14, [x21, #2]
    ldr w8, [x19, #8]    // mov eax, [rbx + X11_WIN_ID]
    str w8, [x21, #4]
    ldr w8, [x19, #36]    // mov eax, [rbx + X11_WM_PROTOCOLS]
    str w8, [x21, #8]
    mov w14, #4    // XA_ATOM
    str w14, [x21, #12]
    mov w14, #32    // format = 32
    strb w14, [x21, #16]
    strb wzr, [x21, #17]
    strh wzr, [x21, #18]
    mov w14, #1    // length = 1 atom
    str w14, [x21, #20]
    ldr w8, [x19, #40]    // mov eax, [rbx + X11_WM_DELETE_WIN]
    str w8, [x21, #24]
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    mov w2, #28
    call sys_write_all
x11_connect.skip_wm_proto:

// Set default window title "Assemblium"
    mov x0, x19
    adrp x1, default_title
    add x1, x1, :lo12:default_title
    mov w2, #10
    call x11_set_title

// 11. CreateGC (opcode 55)
    ldr w8, [x19, #16]    // mov eax, [rbx + X11_RES_BASE]
    orr w8, w8, #0x2
    str w8, [x19, #12]    // mov [rbx + X11_GC_ID], eax
    mov w14, #55    // CreateGC
    strb w14, [x21]
    strb wzr, [x21, #1]
    mov w14, #4    // 16 bytes = 4 dwords
    strh w14, [x21, #2]
    str w8, [x21, #4]    // gcid
    ldr w8, [x19, #8]    // mov eax, [rbx + X11_WIN_ID]
    str w8, [x21, #8]    // drawable
    str wzr, [x21, #12]    // value_mask = 0
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    mov w2, #16
    call sys_write_all
    cmp x8, #0
    b.mi x11_connect.fail

// 12. MapWindow (opcode 8)
    mov w14, #8    // MapWindow
    strb w14, [x21]
    strb wzr, [x21, #1]
    mov w14, #2    // 8 bytes = 2 dwords
    strh w14, [x21, #2]
    ldr w8, [x19, #8]    // mov eax, [rbx + X11_WIN_ID]
    str w8, [x21, #4]
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x21
    mov w2, #8
    call sys_write_all
    cmp x8, #0
    b.mi x11_connect.fail

    mov w8, #0
    b x11_connect.ret

x11_connect.fail_free_setup:
    mov x0, x21
    mov x1, x23
    call mem_free_pages
x11_connect.fail:
    mov x0, x19
    call x11_close
    mov x8, #-1
x11_connect.ret:
    add x28, x28, #4096    // add rsp, XC_FRAME_SZ
    add x28, x28, #664
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// x11_set_title(rdi=x11_ptr, rsi=title_ptr, rdx=title_len)
// ============================================================================
x11_set_title:
    ldr w14, [x0]    // cmp dword [rdi + X11_FD], 0
    cmp w14, #0
    b.lt x11_set_title.ret_now
    cbz x1, x11_set_title.ret_now
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #288    // 24-byte hdr + up to 240-byte title + pad

    mov x19, x0
    mov x21, x1
    mov x22, x2
    cmp x22, #240
    b.ls x11_set_title.len_ok
    mov w22, #240
x11_set_title.len_ok:
    mov x0, x28
    mov w1, #272
    call mem_zero

    add x8, x22, #3
    and x8, x8, #0xfffffffffffffffc    // padded title len
    add x3, x8, #24    // total bytes
    mov x2, x3
    lsr x2, x2, #2    // dwords

    mov w14, #18    // ChangeProperty
    strb w14, [x28]
    strb wzr, [x28, #1]    // Replace
    strh w2, [x28, #2]
    ldr w8, [x19, #8]    // mov eax, [rbx + X11_WIN_ID]
    str w8, [x28, #4]
    mov w14, #39    // XA_WM_NAME
    str w14, [x28, #8]
    mov w14, #31    // XA_STRING
    str w14, [x28, #12]
    mov w14, #8    // format = 8
    strb w14, [x28, #16]
    str w22, [x28, #20]    // length

    str x3, [x28, #-8]!
    add x0, x28, #32
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x2, [x28], #8

    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x28
    call sys_write_all

    add x28, x28, #288
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
x11_set_title.ret_now:
    return

// ============================================================================
// x11_present(rdi=x11_ptr, rsi=fb_ptr) -> rax (0 ok, -1 err)
// Blits framebuffer via PutImage (opcode 72, ZPixmap) in horizontal strips.
// ============================================================================
x11_present:
    ldr w14, [x0]    // cmp dword [rdi + X11_FD], 0
    cmp w14, #0
    b.lt x11_present.err_early
    // cmp qword [rsi + FB_PIXELS], 0
    ldr x14, [x1]
    cbz x14, x11_present.err_early

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #40    // [rsp..rsp+23]=PutImage hdr, [rsp+24]=strip_h, [rsp+28]=y

    mov x19, x0    // x11_ptr
    mov x21, x1    // fb_ptr
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]  ; w
    ldr w23, [x21, #20]    // mov r14d, [r12 + FB_HEIGHT]  ; h
    cmp w22, #0
    b.le x11_present.ok
    cmp w23, #0
    b.le x11_present.ok

// Compute max safe strip_h given X11_MAX_REQ_LEN (and u16 req len <= 65535 dwords)
    ldr w8, [x19, #24]    // mov eax, [rbx + X11_MAX_REQ_LEN]
    cbnz w8, x11_present.max_ok
    mov w8, #16384
x11_present.max_ok:
    mov w13, #65535
    cmp w8, w13
    b.ls x11_present.max_u16
    mov w8, #65535
x11_present.max_u16:
    lsl x8, x8, #2    // max_req_bytes
    sub x8, x8, #24    // minus PutImage header
    ldr w3, [x21, #24]    // mov ecx, [r12 + FB_STRIDE]  ; bytes per row
    mov w2, #0
    udiv x12, x8, x3    // rax = max_strip_h
    msub x2, x12, x3, x8
    mov x8, x12
    cbnz x8, x11_present.sh_nz
    mov w8, #1
x11_present.sh_nz:
    cmp w8, #16
    b.ls x11_present.sh_ok
    mov w8, #16
x11_present.sh_ok:
    str w8, [x28, #24]    // strip_h
    mov w24, #0    // y = 0

x11_present.strip_loop:
    cmp w24, w23
    b.ge x11_present.ok
    mov w20, w23
    sub w20, w20, w24    // rem = h - y
    ldr w15, [x28, #24]
    cmp w20, w15
    b.ls x11_present.sh_use
    ldr w20, [x28, #24]    // sh = min(strip_h, h - y)
x11_present.sh_use:
// strip_bytes = sh * stride
    ldr w8, [x21, #24]    // mov eax, [r12 + FB_STRIDE]
    mul x8, x20, x8    // strip_bytes
    add x3, x8, #24
    lsr x3, x3, #2    // req_len in dwords

// Fill 24-byte PutImage header
    mov w14, #72    // PutImage opcode
    strb w14, [x28]
    mov w14, #2    // format = ZPixmap
    strb w14, [x28, #1]
    strh w3, [x28, #2]    // req_len
    ldr w2, [x19, #8]    // mov edx, [rbx + X11_WIN_ID]
    str w2, [x28, #4]
    ldr w2, [x19, #12]    // mov edx, [rbx + X11_GC_ID]
    str w2, [x28, #8]
    strh w22, [x28, #12]    // width
    strh w20, [x28, #14]    // height = sh
    strh wzr, [x28, #16]    // dst_x = 0
    strh w24, [x28, #18]    // dst_y = y
    strb wzr, [x28, #20]    // left_pad = 0
    ldrb w14, [x19, #28]    // mov dl, [rbx + X11_ROOT_DEPTH]
    bfi x2, x14, #0, #8
    strb w2, [x28, #21]    // depth (24 or 32)
    strh wzr, [x28, #22]

    str x8, [x28, #-8]!    // save strip_bytes
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    add x1, x28, #8
    mov w2, #24
    call sys_write_all
    ldr x2, [x28], #8    // strip_bytes
    cmp x8, #0
    b.mi x11_present.fail

// Write pixel strip
    ldr w8, [x21, #24]    // mov eax, [r12 + FB_STRIDE]
    mul x8, x24, x8
    ldr x15, [x21]    // add rax, [r12 + FB_PIXELS]
    add x8, x8, x15
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    mov x1, x8
    call sys_write_all
    cmp x8, #0
    b.mi x11_present.fail

    add w24, w24, w20
    b x11_present.strip_loop

x11_present.ok:
    mov w8, #0
    b x11_present.done
x11_present.fail:
    mov x8, #-1
x11_present.done:
    add x28, x28, #40
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
x11_present.err_early:
    mov x8, #-1
    return

// ============================================================================
// x11_poll_event(rdi=x11_ptr, rsi=extra_fd, rdx=timeout_ms, rcx=out_ev_ptr) -> rax
// Returns: 1 = X11 event in out_ev_ptr, 2 = extra_fd readable, 0 = timeout, -1 = err/close
// ============================================================================
x11_poll_event:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88    // [rsp..rsp+15]=pollfd[2], [rsp+16..rsp+47]=evbuf[32], [rsp+48..]=scratch

    mov x19, x0    // x11_ptr
    mov w21, w1    // extra_fd
    mov w22, w2    // timeout_ms
    mov x23, x3    // out_ev_ptr

x11_poll_event.poll_again:
// Setup pollfd[0] = X11_FD
    ldr w8, [x19]    // mov eax, [rbx + X11_FD]
    cmp w8, #0
    b.mi x11_poll_event.err
    str w8, [x28]
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]
    mov w1, #1    // nfds = 1
    cmp w21, #0
    b.mi x11_poll_event.do_poll
    str w21, [x28, #8]
    mov w14, #1
    strh w14, [x28, #12]
    strh wzr, [x28, #14]
    mov w1, #2
x11_poll_event.do_poll:
    mov x0, x28
    mov w2, w22
    call sys_poll
    cmn x8, #4
    b.eq x11_poll_event.poll_again
    cmp x8, #0
    b.mi x11_poll_event.err
    b.eq x11_poll_event.timeout

// Check X11_FD revents
    ldrh w8, [x28, #6]
    tst w8, #0x1
    b.ne x11_poll_event.read_x11
    tst w8, #0x18
    b.ne x11_poll_event.err

// Check extra_fd revents
    cmp w21, #0
    b.mi x11_poll_event.timeout
    ldrh w8, [x28, #14]
    mov w13, #25
    tst w8, w13
    b.ne x11_poll_event.extra_ready
    b x11_poll_event.timeout

x11_poll_event.read_x11:
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    add x1, x28, #16
    mov w2, #32
    call sys_read_full
    cmp x8, #32
    b.ne x11_poll_event.err

// If unexpected reply packet (type==1), drain any extra words
    ldrb w8, [x28, #16]
    cmp w8, #1
    b.ne x11_poll_event.dispatch_ev
    ldr w24, [x28, #20]    // extra dwords
    lsl x24, x24, #2
x11_poll_event.drain_rep:
    cbz x24, x11_poll_event.drain_done
    mov x2, x24
    cmp x2, #32
    b.ls x11_poll_event.dr_sz
    mov w2, #32
x11_poll_event.dr_sz:
    ldr w0, [x19]    // mov edi, [rbx + X11_FD]
    add x1, x28, #48
    call sys_read_full
    cmp x8, #0
    b.le x11_poll_event.err
    sub x24, x24, x8
    b x11_poll_event.drain_rep
x11_poll_event.drain_done:
    mov w22, #0    // subsequent poll is non-blocking
    b x11_poll_event.poll_again

x11_poll_event.dispatch_ev:
// Zero out_ev_ptr
    mov x0, x23
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero

    ldrb w8, [x28, #16]
    and w8, w8, #0x7f    // mask SendEvent bit

    cmp w8, #12    // Expose
    b.eq x11_poll_event.ev_expose
    cmp w8, #22    // ConfigureNotify
    b.eq x11_poll_event.ev_configure
    cmp w8, #4    // ButtonPress
    b.eq x11_poll_event.ev_button
    cmp w8, #6    // MotionNotify
    b.eq x11_poll_event.ev_motion
    cmp w8, #2    // KeyPress
    b.eq x11_poll_event.ev_keypress
    cmp w8, #33    // ClientMessage
    b.eq x11_poll_event.ev_client_msg

// Ignored X11 event: poll again with timeout=0 to check queued events
    mov w22, #0
    b x11_poll_event.poll_again

x11_poll_event.ev_expose:
    mov w14, #1    // mov dword [r14 + EV_TYPE], EV_EXPOSE
    str w14, [x23]
    mov w8, #1
    b x11_poll_event.done

x11_poll_event.ev_configure:
    ldrh w8, [x28, #36]    // width
    ldrh w3, [x28, #38]    // height
    cbz w8, x11_poll_event.ev_ignore
    cbz w3, x11_poll_event.ev_ignore
    ldr w15, [x19, #44]    // cmp eax, [rbx + X11_WIDTH]
    cmp w8, w15
    b.ne x11_poll_event.do_resize
    ldr w15, [x19, #48]    // cmp ecx, [rbx + X11_HEIGHT]
    cmp w3, w15
    b.eq x11_poll_event.ev_ignore
x11_poll_event.do_resize:
    str w8, [x19, #44]    // mov [rbx + X11_WIDTH], eax
    str w3, [x19, #48]    // mov [rbx + X11_HEIGHT], ecx
    mov w14, #2    // mov dword [r14 + EV_TYPE], EV_RESIZE
    str w14, [x23]
    str w8, [x23, #24]    // mov [r14 + EV_W], eax
    str w3, [x23, #28]    // mov [r14 + EV_H], ecx
    mov w8, #1
    b x11_poll_event.done

x11_poll_event.ev_button:
    mov w14, #4    // mov dword [r14 + EV_TYPE], EV_MOUSE_DOWN
    str w14, [x23]
    ldrb w8, [x28, #17]    // button
    str w8, [x23, #20]    // mov [r14 + EV_BUTTON], eax
    ldrsh w8, [x28, #40]    // event_x
    str w8, [x23, #4]    // mov [r14 + EV_X], eax
    ldrsh w8, [x28, #42]    // event_y
    str w8, [x23, #8]    // mov [r14 + EV_Y], eax
    mov w8, #1
    b x11_poll_event.done

x11_poll_event.ev_motion:
    mov w14, #5    // mov dword [r14 + EV_TYPE], EV_MOUSE_MOVE
    str w14, [x23]
    ldrsh w8, [x28, #40]
    str w8, [x23, #4]    // mov [r14 + EV_X], eax
    ldrsh w8, [x28, #42]
    str w8, [x23, #8]    // mov [r14 + EV_Y], eax
    mov w8, #1
    b x11_poll_event.done

x11_poll_event.ev_client_msg:
    ldr w8, [x28, #28]    // data32[0]
    ldr w15, [x19, #40]    // cmp eax, [rbx + X11_WM_DELETE_WIN]
    cmp w8, w15
    b.ne x11_poll_event.ev_ignore
    mov w14, #6    // mov dword [r14 + EV_TYPE], EV_CLOSE
    str w14, [x23]
    mov w8, #1
    b x11_poll_event.done

x11_poll_event.ev_keypress:
    ldrb w3, [x28, #17]    // keycode
    ldrh w2, [x28, #44]    // X11 modifier state
// Normalize mods: Shift(1)->MOD_SHIFT(1), Control(4)->MOD_CTRL(2), Mod1(8)->MOD_ALT(4)
    mov w4, #0
    tst w2, #0x1
    b.eq x11_poll_event.m_ctrl
    orr w4, w4, #0x1    // or r8d, MOD_SHIFT
x11_poll_event.m_ctrl:
    tst w2, #0x4
    b.eq x11_poll_event.m_alt
    orr w4, w4, #0x2    // or r8d, MOD_CTRL
x11_poll_event.m_alt:
    tst w2, #0x8
    b.eq x11_poll_event.m_done
    orr w4, w4, #0x4    // or r8d, MOD_ALT
x11_poll_event.m_done:
// Look up keysym in X11_KEYMAP_PTR
    ldr x5, [x19, #64]    // mov r9, [rbx + X11_KEYMAP_PTR]
    cbz x5, x11_poll_event.ev_ignore
    ldr w15, [x19, #52]    // cmp ecx, [rbx + X11_MIN_KEYCODE]
    cmp w3, w15
    b.lo x11_poll_event.ev_ignore
    ldr w15, [x19, #56]    // cmp ecx, [rbx + X11_MAX_KEYCODE]
    cmp w3, w15
    b.hi x11_poll_event.ev_ignore
    ldr w15, [x19, #52]    // sub ecx, [rbx + X11_MIN_KEYCODE]
    sub w3, w3, w15
    ldr w9, [x19, #60]    // mov r10d, [rbx + X11_KEYSYMS_PER_CODE]
    cbz w9, x11_poll_event.ev_ignore
    mul x3, x9, x3    // base index in keysym array

// Choose column: 1 if Shift and keysyms_per_code > 1, else 0
    mov w10, #0
    tst w4, #0x1    // test r8d, MOD_SHIFT
    b.eq x11_poll_event.ks_fetch
    cmp w9, #1
    b.ls x11_poll_event.ks_fetch
    mov w10, #1
x11_poll_event.ks_fetch:
    add x8, x3, x10
    ldr w8, [x5, x8, lsl #2]    // keysym
    cbnz w8, x11_poll_event.ks_caps
// Fallback to column 0 if shifted column is NoSymbol (0)
    ldr w8, [x5, x3, lsl #2]
    cbz w8, x11_poll_event.ev_ignore
// If Shift pressed and lowercase a..z, uppercase it
    tst w4, #0x1    // test r8d, MOD_SHIFT
    b.eq x11_poll_event.ks_caps
    cmp w8, #97
    b.lo x11_poll_event.ks_caps
    cmp w8, #122
    b.hi x11_poll_event.ks_caps
    sub w8, w8, #32
x11_poll_event.ks_caps:
// Handle CapsLock (bit 1 of X11 state) for a..z / A..Z
    tst w2, #0x2
    b.eq x11_poll_event.ks_map
    cmp w8, #97
    b.lo x11_poll_event.caps_up
    cmp w8, #122
    b.hi x11_poll_event.ks_map
    sub w8, w8, #32
    b x11_poll_event.ks_map
x11_poll_event.caps_up:
    cmp w8, #65
    b.lo x11_poll_event.ks_map
    cmp w8, #90
    b.hi x11_poll_event.ks_map
    add w8, w8, #32

x11_poll_event.ks_map:
// Printable ASCII 0x20..0x7E
    cmp w8, #32
    b.lo x11_poll_event.ks_special
    cmp w8, #126
    b.ls x11_poll_event.ks_emit

x11_poll_event.ks_special:
    mov w13, #65288
    cmp w8, w13
    b.eq x11_poll_event.k_bs
    mov w13, #65293
    cmp w8, w13
    b.eq x11_poll_event.k_enter
    mov w13, #65421    // KP_Enter
    cmp w8, w13
    b.eq x11_poll_event.k_enter
    mov w13, #65307
    cmp w8, w13
    b.eq x11_poll_event.k_esc
    mov w13, #65289
    cmp w8, w13
    b.eq x11_poll_event.k_tab
    mov w13, #65362
    cmp w8, w13
    b.eq x11_poll_event.k_up
    mov w13, #65364
    cmp w8, w13
    b.eq x11_poll_event.k_down
    mov w13, #65361
    cmp w8, w13
    b.eq x11_poll_event.k_left
    mov w13, #65363
    cmp w8, w13
    b.eq x11_poll_event.k_right
    mov w13, #65365
    cmp w8, w13
    b.eq x11_poll_event.k_pgup
    mov w13, #65366
    cmp w8, w13
    b.eq x11_poll_event.k_pgdn
    mov w13, #65360
    cmp w8, w13
    b.eq x11_poll_event.k_home
    mov w13, #65367
    cmp w8, w13
    b.eq x11_poll_event.k_end
    mov w13, #65535
    cmp w8, w13
    b.eq x11_poll_event.k_del
    mov w13, #65481
    cmp w8, w13
    b.eq x11_poll_event.k_f12
    b x11_poll_event.ev_ignore

x11_poll_event.k_bs:
    mov w8, #257    // .k_bs:    mov eax, UIKEY_BACKSPACE
    b x11_poll_event.ks_emit
x11_poll_event.k_enter:
    mov w8, #258    // .k_enter: mov eax, UIKEY_ENTER
    b x11_poll_event.ks_emit
x11_poll_event.k_esc:
    mov w8, #259    // .k_esc:   mov eax, UIKEY_ESCAPE
    b x11_poll_event.ks_emit
x11_poll_event.k_tab:
    mov w8, #260    // .k_tab:   mov eax, UIKEY_TAB
    b x11_poll_event.ks_emit
x11_poll_event.k_up:
    mov w8, #261    // .k_up:    mov eax, UIKEY_UP
    b x11_poll_event.ks_emit
x11_poll_event.k_down:
    mov w8, #262    // .k_down:  mov eax, UIKEY_DOWN
    b x11_poll_event.ks_emit
x11_poll_event.k_left:
    mov w8, #263    // .k_left:  mov eax, UIKEY_LEFT
    b x11_poll_event.ks_emit
x11_poll_event.k_right:
    mov w8, #264    // .k_right: mov eax, UIKEY_RIGHT
    b x11_poll_event.ks_emit
x11_poll_event.k_pgup:
    mov w8, #265    // .k_pgup:  mov eax, UIKEY_PGUP
    b x11_poll_event.ks_emit
x11_poll_event.k_pgdn:
    mov w8, #266    // .k_pgdn:  mov eax, UIKEY_PGDN
    b x11_poll_event.ks_emit
x11_poll_event.k_home:
    mov w8, #267    // .k_home:  mov eax, UIKEY_HOME
    b x11_poll_event.ks_emit
x11_poll_event.k_end:
    mov w8, #268    // .k_end:   mov eax, UIKEY_END
    b x11_poll_event.ks_emit
x11_poll_event.k_del:
    mov w8, #269    // .k_del:   mov eax, UIKEY_DELETE
    b x11_poll_event.ks_emit
x11_poll_event.k_f12:
    mov w8, #270    // .k_f12:   mov eax, UIKEY_F12

x11_poll_event.ks_emit:
    mov w14, #3    // mov dword [r14 + EV_TYPE], EV_KEYPRESS
    str w14, [x23]
    str w8, [x23, #12]    // mov [r14 + EV_KEY], eax
    str w4, [x23, #16]    // mov [r14 + EV_MODS], r8d
    mov w8, #1
    b x11_poll_event.done

x11_poll_event.ev_ignore:
    mov w22, #0
    b x11_poll_event.poll_again

x11_poll_event.extra_ready:
    mov w8, #2
    b x11_poll_event.done
x11_poll_event.timeout:
    mov w8, #0
    b x11_poll_event.done
x11_poll_event.err:
    mov x8, #-1
x11_poll_event.done:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// x11_close(rdi=x11_ptr)
// ============================================================================
x11_close:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr w8, [x19]    // mov eax, [rbx + X11_FD]
    cmp w8, #0
    b.mi x11_close.free_km
    mov w0, w8
    call sys_close
    mov w14, #-1    // mov dword [rbx + X11_FD], -1
    str w14, [x19]
x11_close.free_km:
    ldr x0, [x19, #64]    // mov rdi, [rbx + X11_KEYMAP_PTR]
    cbz x0, x11_close.done
    ldr x1, [x19, #72]    // mov rsi, [rbx + X11_KEYMAP_SIZE]
    call mem_free_pages
    str xzr, [x19, #64]    // mov qword [rbx + X11_KEYMAP_PTR], 0
    str xzr, [x19, #72]    // mov qword [rbx + X11_KEYMAP_SIZE], 0
x11_close.done:
    ldr x19, [x28], #8
    return
