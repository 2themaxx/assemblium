// host.S - the Android app around the browser, hand-written arm64 (AAPCS64, C library calls).
//
// NativeActivity loads this library; the app has no Java code of its own. The library owns the
// window, the touch and key input and the soft keyboard. The browser itself is the ordinary
// static binary, shipped as libassemblium.so and started as a child process. See
// arm64/android.S for the protocol between the two.
//
// Everything here runs on the activity's main thread and nothing in it waits for the browser.

.include "android.inc"
.arch armv8-a

// NDK structures
.set ACT_ENV, 16                    // ANativeActivity
.set ACT_CLAZZ, 24
.set ACT_DATA, 32
.set ACT_INSTANCE, 56
.set ACT_ASSETS, 64
.set CB_DESTROY, 40                 // ANativeActivityCallbacks
.set CB_WIN_CREATED, 56
.set CB_WIN_RESIZED, 64
.set CB_WIN_REDRAW, 72
.set CB_WIN_DESTROYED, 80
.set CB_QUEUE_CREATED, 88
.set CB_QUEUE_DESTROYED, 96
.set CB_CONTENT_RECT, 104
.set JNI_FindClass, 48              // JNINativeInterface
.set JNI_ExceptionClear, 136
.set JNI_PushLocalFrame, 152
.set JNI_PopLocalFrame, 160
.set JNI_NewObject, 224
.set JNI_GetObjectClass, 248
.set JNI_GetMethodID, 264
.set JNI_CallObjectMethod, 272
.set JNI_CallBooleanMethod, 296
.set JNI_CallIntMethod, 392
.set JNI_NewStringUTF, 1336
.set JNI_GetStringUTFChars, 1352
.set JNI_ExceptionCheck, 1824

// per-activity state, x19 in every callback
.set S_ACT, 0
.set S_WINDOW, 8
.set S_QUEUE, 16
.set S_FRAMES, 24                   // mapping of the shared frames
.set S_SOCK, 32                     // -1 when there is no browser
.set S_PID, 36
.set S_SCALE2, 40                   // screen pixels per browser pixel, times 2
.set S_WINW, 44                     // whole window, browser pixels
.set S_WINH, 48
.set S_X, 52                        // part not covered by system bars or the keyboard
.set S_Y, 56
.set S_W, 60
.set S_H, 64
.set S_HAVE, 68                     // a frame has arrived
.set S_MSG, 72                      // the frame we own: number, w, h, flags
.set S_RECT, 88                     // ARect of the content, screen pixels
.set S_DOWNX, 104
.set S_DOWNY, 108
.set S_LASTY, 112
.set S_MOVED, 116
.set S_VEL, 120
.set S_TAPPED, 124
.set S_LASTT, 128                   // ns
.set S_IME, 136
.set S_EV, 144                      // event being sent
.set S_SIZE, 176

.set SLOP, 8                        // a finger that moves less than this is a tap

.macro fn name, frame=0
\name:
    sub sp, sp, #(64 + \frame)
    stp x29, x30, [sp]
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    .set FRAME, 64 + \frame
.endm
.macro end
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x29, x30, [sp]
    add sp, sp, #FRAME
    ret
.endm
.macro jni off                      // x1... = arguments after env
    ldr x0, [x19, #S_ACT]
    ldr x0, [x0, #ACT_ENV]
    ldr x16, [x0]
    ldr x16, [x16, #\off]
    blr x16
.endm

.section .rodata, "a", %progbits
s_browser:  .asciz "libassemblium.so"
s_log:      .asciz "/assemblium.log"
s_memfd:    .asciz "assemblium-frames"
s_display:  .asciz "--display"
s_android:  .asciz "android"
s_width:    .asciz "--width"
s_height:   .asciz "--height"
s_datadir:  .asciz "--data-dir"
s_int:      .asciz "%d"
s_v_view:   .asciz "()Landroid/view/View;"
s_v_window: .asciz "()Landroid/view/Window;"
s_v_intent: .asciz "()Landroid/content/Intent;"
s_v_string: .asciz "()Ljava/lang/String;"
s_v_int:    .asciz "()I"
s_i_int:    .asciz "(I)I"
s_getwin:   .asciz "getWindow"
s_getdecor: .asciz "getDecorView"
s_service:  .asciz "getSystemService"
s_v_service: .asciz "(Ljava/lang/String;)Ljava/lang/Object;"
s_ime:      .asciz "input_method"
s_show:     .asciz "showSoftInput"
s_v_show:   .asciz "(Landroid/view/View;I)Z"
s_hide:     .asciz "hideSoftInputFromWindow"
s_v_hide:   .asciz "(Landroid/os/IBinder;I)Z"
s_token:    .asciz "getWindowToken"
s_v_token:  .asciz "()Landroid/os/IBinder;"
s_getw:     .asciz "getWidth"
s_geth:     .asciz "getHeight"
s_getint:   .asciz "getIntent"
s_getdata:  .asciz "getDataString"
s_keyevent: .asciz "android/view/KeyEvent"
s_init:     .asciz "<init>"
s_keysig:   .asciz "(JJIIIIII)V"
s_getchar:  .asciz "getUnicodeChar"

// Android key code, browser key
.balign 4
keymap:
    .hword 67, 0x101                // DEL: backspace
    .hword 66, 0x102                // ENTER
    .hword 160, 0x102               // NUMPAD_ENTER
    .hword 111, 0x103               // ESCAPE
    .hword 61, 0x104                // TAB
    .hword 19, 0x105                // DPAD_UP
    .hword 20, 0x106                // DPAD_DOWN
    .hword 21, 0x107                // DPAD_LEFT
    .hword 22, 0x108                // DPAD_RIGHT
    .hword 92, 0x109                // PAGE_UP
    .hword 93, 0x10a                // PAGE_DOWN
    .hword 122, 0x10b               // MOVE_HOME
    .hword 123, 0x10c               // MOVE_END
    .hword 112, 0x10d               // FORWARD_DEL
    .hword 142, 0x10e               // F12
    .hword 0, 0

.section .text, "ax", %progbits

// ---------------------------------------------------------------- JNI helpers

// jcall(x0 object, x1 name, x2 signature, x3 and x5 arguments, x4 JNI_Call*Method) -> x0, 0 on error
fn jcall, 16
    str x5, [sp, #64]
    cbz x0, 9f
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    mov x24, x4
    mov x1, x0
    jni JNI_GetObjectClass
    mov x1, x0
    mov x2, x21
    mov x3, x22
    jni JNI_GetMethodID
    cbz x0, 8f
    mov x2, x0
    mov x1, x20
    mov x3, x23
    ldr x4, [sp, #64]
    ldr x0, [x19, #S_ACT]
    ldr x0, [x0, #ACT_ENV]
    ldr x16, [x0]
    ldr x16, [x16, x24]
    blr x16
    mov x20, x0
    jni JNI_ExceptionCheck
    tst w0, #0xff
    mov x0, x20
    b.eq 9f
8:  jni JNI_ExceptionClear
    mov x0, #0
9:  end

// jobject(x0 object, x1 name, x2 signature) and jint(x0 object, x1 name)
jobject:
    mov x4, #JNI_CallObjectMethod
    b jcall
jint:
    adr_l x2, s_v_int
    mov x4, #JNI_CallIntMethod
    b jcall

// decor_view() -> x0 the window's top view, in the caller's local frame
fn decor_view
    ldr x0, [x19, #S_ACT]
    ldr x0, [x0, #ACT_CLAZZ]
    adr_l x1, s_getwin
    adr_l x2, s_v_window
    bl jobject
    adr_l x1, s_getdecor
    adr_l x2, s_v_view
    bl jobject
    end

// ---------------------------------------------------------------- geometry

// Work out the window size and the visible part from the views, and tell the browser.
// ANativeWindow_getWidth is no use once set_buffers has run: it returns the buffer size.
fn update_geometry
    mov w1, #8
    jni JNI_PushLocalFrame
    bl decor_view
    mov x20, x0
    adr_l x1, s_getw
    bl jint
    mov w21, w0
    mov x0, x20
    adr_l x1, s_geth
    bl jint
    mov w22, w0
    mov x1, #0
    jni JNI_PopLocalFrame
    cbnz w21, 1f                    // the window appears before the first layout; then
    ldr x0, [x19, #S_WINDOW]        // its buffers still have the screen's size
    cbz x0, 9f
    bl ANativeWindow_getWidth
    mov w21, w0
    ldr x0, [x19, #S_WINDOW]
    bl ANativeWindow_getHeight
    mov w22, w0
1:  cmp w21, #0
    b.le 9f
    cmp w22, #0
    b.le 9f
    ldr w9, [x19, #S_SCALE2]
    ldp w10, w11, [x19, #S_RECT]
    ldp w12, w13, [x19, #S_RECT + 8]
    cmp w12, w10
    ccmp w13, w11, #4, gt
    b.gt 1f
    mov w10, #0                     // no content rectangle yet: use the whole window
    mov w11, #0
    mov w12, w21
    mov w13, w22
1:  sub w12, w12, w10
    sub w13, w13, w11
    lsl w21, w21, #1
    udiv w21, w21, w9
    lsl w22, w22, #1
    udiv w22, w22, w9
    lsl w10, w10, #1
    udiv w10, w10, w9
    lsl w11, w11, #1
    udiv w11, w11, w9
    lsl w12, w12, #1
    udiv w12, w12, w9
    lsl w13, w13, #1
    udiv w13, w13, w9
    mov w14, #MAX_DIM
    cmp w12, w14
    csel w12, w12, w14, lo
    cmp w13, w14
    csel w13, w13, w14, lo
    ldp w14, w15, [x19, #S_WINW]
    ldp w23, w24, [x19, #S_W]
    stp w10, w11, [x19, #S_X]
    stp w12, w13, [x19, #S_W]
    stp w21, w22, [x19, #S_WINW]
    cmp w14, w21
    ccmp w15, w22, #0, eq
    b.eq 2f
    bl set_buffers
2:  ldp w12, w13, [x19, #S_W]
    cmp w12, w23
    ccmp w13, w24, #0, eq
    b.eq 9f
    bl clear_event
    ldp w12, w13, [x19, #S_W]
    mov w9, #EV_RESIZE
    str w9, [x19, #S_EV + EV_TYPE]
    stp w12, w13, [x19, #S_EV + EV_W]
    bl send_event
9:  end

// The window gets buffers of browser size; the system scales them to the screen.
fn set_buffers
    ldr x0, [x19, #S_WINDOW]
    cbz x0, 9f
    ldp w1, w2, [x19, #S_WINW]
    cbz w1, 9f
    mov w3, #2                      // WINDOW_FORMAT_RGBX_8888
    bl ANativeWindow_setBuffersGeometry
9:  end

// ---------------------------------------------------------------- drawing

fn draw, 64
    ldr x0, [x19, #S_WINDOW]
    cbz x0, 9f
    add x1, sp, #64                 // ANativeWindow_Buffer: w, h, stride, format, bits
    mov x2, #0
    bl ANativeWindow_lock
    cbnz w0, 9f
    ldr w9, [sp, #64 + 12]          // RGBA or RGBX, not the activity's default of RGB 565
    cmp w9, #2
    b.hi 8f
    ldr x20, [sp, #64 + 16]         // row being written
    mov w21, #0                     // its number
1:  ldr w9, [sp, #64 + 4]
    cmp w21, w9
    b.hs 8f
    ldr w22, [sp, #64]              // width of the buffer
    ldr w9, [x19, #S_HAVE]
    cbz w9, 5f
    ldp w10, w11, [x19, #S_X]
    subs w12, w21, w11              // row of the frame
    b.lo 5f
    ldp w13, w14, [x19, #S_MSG + 4] // frame size
    ldr w15, [x19, #S_H]
    cmp w14, w15                    // an old frame may be taller than the space left
    csel w14, w14, w15, lo
    cmp w12, w14
    b.hs 5f
    ldr w15, [x19, #S_W]
    cmp w13, w15
    csel w15, w13, w15, lo
    subs w22, w22, w10
    b.ls 5f
    cmp w15, w22
    csel w23, w15, w22, lo          // pixels to copy
    ldr w22, [sp, #64]
    umull x9, w12, w13
    ldr w12, [x19, #S_MSG]          // frame number
    mov x14, #FRAME_MAX
    mul x12, x12, x14
    add x9, x12, x9, lsl #2
    ldr x12, [x19, #S_FRAMES]
    add x24, x12, x9                // source row
    mov x0, x20
    mov w1, #0
    ubfiz x2, x10, #2, #32
    bl memset
    ldr w10, [x19, #S_X]
    add x0, x20, w10, uxtw #2
    mov x1, x24
    ubfiz x2, x23, #2, #32
    bl memcpy
    ldr w10, [x19, #S_X]
    add w10, w10, w23
    add x0, x20, w10, uxtw #2
    sub w22, w22, w10
    b 6f
5:  ldr w22, [sp, #64]
    mov x0, x20
6:  mov w1, #0
    ubfiz x2, x22, #2, #32
    bl memset
    ldr w9, [sp, #64 + 8]
    add x20, x20, w9, uxtw #2
    add w21, w21, #1
    b 1b
8:  ldr x0, [x19, #S_WINDOW]
    bl ANativeWindow_unlockAndPost
9:  end

// ---------------------------------------------------------------- browser process

clear_event:
    stp xzr, xzr, [x19, #S_EV]
    stp xzr, xzr, [x19, #S_EV + 16]
    ret

fn send_event
    ldr w0, [x19, #S_SOCK]
    tbnz w0, #31, 9f
    add x1, x19, #S_EV
    mov x2, #EV_SIZE
    mov w3, #0x4040                 // MSG_NOSIGNAL | MSG_DONTWAIT: drop input if it hangs
    bl send
9:  end

// The address the app was asked to open, in the caller's local JNI frame -> x0 string or 0
fn intent_url
    ldr x0, [x19, #S_ACT]
    ldr x0, [x0, #ACT_CLAZZ]
    adr_l x1, s_getint
    adr_l x2, s_v_intent
    bl jobject
    adr_l x1, s_getdata
    adr_l x2, s_v_string
    bl jobject
    cbz x0, 9f
    mov x1, x0
    mov x2, #0
    jni JNI_GetStringUTFChars
    cbz x0, 9f
    ldrb w9, [x0]                   // never let an address pass for an option
    cmp w9, #'-'
    csel x0, xzr, x0, eq
9:  end

// Paths live on the stack: the browser at 64, the log at 576, then numbers, argv and Dl_info.
.set P_EXE, 64
.set P_LOG, 576
.set P_W, 1088
.set P_H, 1104
.set P_ARGV, 1120
.set P_DLI, 1216
.set P_SOCKS, 1248
fn start_browser, 1216
    ldr w9, [x19, #S_PID]
    cbnz w9, 9f
    ldr w9, [x19, #S_W]
    cbz w9, 9f
    mov w0, #-1                     // collect the browser of an activity that was closed
    mov x1, #0
    mov w2, #1                      // WNOHANG
    bl waitpid
    adr_l x0, on_input               // any address in this library
    add x1, sp, #P_DLI
    bl dladdr
    cbz w0, 9f
    add x0, sp, #P_EXE              // libassemblium.so sits next to this library
    ldr x1, [sp, #P_DLI]
    mov x2, #480
    bl strlcpy
    add x0, sp, #P_EXE
    mov w1, #'/'
    bl strrchr
    cbz x0, 9f
    add x0, x0, #1
    adr_l x1, s_browser
    mov x2, #24
    bl strlcpy
    add x0, sp, #P_LOG
    ldr x1, [x19, #S_ACT]
    ldr x1, [x1, #ACT_DATA]
    mov x2, #480
    bl strlcpy
    add x0, sp, #P_LOG
    adr_l x1, s_log
    mov x2, #512
    bl strlcat
    add x0, sp, #P_W
    mov x1, #16
    adr_l x2, s_int
    ldr w3, [x19, #S_W]
    bl snprintf
    add x0, sp, #P_H
    mov x1, #16
    adr_l x2, s_int
    ldr w3, [x19, #S_H]
    bl snprintf

    add x9, sp, #P_ARGV
    add x10, sp, #P_EXE
    adr_l x11, s_display
    stp x10, x11, [x9]
    adr_l x10, s_android
    adr_l x11, s_width
    stp x10, x11, [x9, #16]
    add x10, sp, #P_W
    adr_l x11, s_height
    stp x10, x11, [x9, #32]
    add x10, sp, #P_H
    adr_l x11, s_datadir
    stp x10, x11, [x9, #48]
    ldr x10, [x19, #S_ACT]
    ldr x10, [x10, #ACT_DATA]
    stp x10, xzr, [x9, #64]
    str xzr, [x9, #80]
    mov w1, #8
    jni JNI_PushLocalFrame
    bl intent_url
    str x0, [sp, #P_ARGV + 72]

    adr_l x0, s_memfd               // memfd_create; the C library has it from Android 11
    mov x1, #1                      // MFD_CLOEXEC
    mov x8, #279
    svc #0
    tbnz x0, #63, 8f
    mov w20, w0
    ldr x1, =SHM_SIZE
    bl ftruncate
    mov x0, #0
    ldr x1, =SHM_SIZE
    mov w2, #3
    mov w3, #1
    mov w4, w20
    mov x5, #0
    bl mmap
    cmn x0, #1
    b.eq 8f
    str x0, [x19, #S_FRAMES]
    mov w0, #1                      // AF_UNIX
    mov w1, #5                      // SOCK_SEQPACKET
    movk w1, #8, lsl #16            // SOCK_CLOEXEC
    mov w2, #0
    add x3, sp, #P_SOCKS
    bl socketpair
    cbnz w0, 8f

    bl fork
    cbz w0, .Lchild
    str w0, [x19, #S_PID]
    mov w21, w0
    ldr w0, [sp, #P_SOCKS + 4]
    bl close
    mov w0, w20
    bl close
    ldr w0, [sp, #P_SOCKS]
    tbnz w21, #31, 7f
    str w0, [x19, #S_SOCK]
    bl ALooper_forThread
    ldr w1, [x19, #S_SOCK]
    mov w2, #-2                     // ALOOPER_POLL_CALLBACK
    mov w3, #1                      // ALOOPER_EVENT_INPUT
    adr_l x4, on_browser
    mov x5, x19
    bl ALooper_addFd
    b 8f
7:  bl close
8:  mov x1, #0
    jni JNI_PopLocalFrame
9:  end

.Lchild:
    add x0, sp, #P_LOG
    mov w1, #0x241                  // O_WRONLY | O_CREAT | O_TRUNC
    mov w2, #0600
    bl open
    mov w21, w0
    tbnz w0, #31, 1f
    mov w1, #1
    bl dup2
    mov w0, w21
    mov w1, #2
    bl dup2
1:  mov w0, w20                     // move both out of the way of 3 and 4 first
    mov w1, #0
    mov w2, #10
    bl fcntl
    mov w20, w0
    ldr w0, [sp, #P_SOCKS + 4]
    mov w1, #0                      // F_DUPFD
    mov w2, #10
    bl fcntl
    mov w21, w0
    mov w1, #3
    bl dup2
    mov w0, w20
    mov w1, #4
    bl dup2
    mov w0, w20
    bl close
    mov w0, w21
    bl close
    add x0, sp, #P_EXE
    add x1, sp, #P_ARGV
    adrp x2, :got:environ
    ldr x2, [x2, :got_lo12:environ]
    ldr x2, [x2]
    bl execve
    mov w0, #127
    bl _exit

// take_frame() -> w0 = 1 if there was a new one
fn take_frame
    ldr x9, [x19, #S_FRAMES]
    mov x10, #SHM_CTL
    add x9, x9, x10
    ldar w10, [x9]
    mov w0, #0
    tbz w10, #2, 9f                 // only we clear CTL_NEW, so it stays set until the swap
    ldr w11, [x19, #S_MSG]
    swap_free w10, w11, x9, w12
    and w10, w10, #3
    cmp w10, #2                     // never index past the mapping
    b.hi 9f
    add x11, x9, #CTL_HDR
    add x11, x11, x10, lsl #4
    ldp w12, w13, [x11]
    ldr w14, [x11, #8]
    mov w15, #MAX_DIM
    cmp w12, w15
    csel w12, w12, w15, lo
    cmp w13, w15
    csel w13, w13, w15, lo
    stp w10, w12, [x19, #S_MSG]
    stp w13, w14, [x19, #S_MSG + 8]
    mov w0, #1
    str w0, [x19, #S_HAVE]
9:  end

// on_browser(fd, events, state): frames from the browser -> 1 to stay registered
fn on_browser, 16
    mov x19, x2
    mov w21, #0                     // new frames
1:  ldr w0, [x19, #S_SOCK]
    add x1, sp, #64
    mov x2, #16
    mov w3, #0x40                   // MSG_DONTWAIT
    bl recv
    cmp x0, #0
    b.le 2f
    mov w21, #1
    b 1b                            // only the newest frame counts
2:  cbz x0, 5f
    bl __errno
    ldr w0, [x0]
    cmp w0, #11                     // EAGAIN
    b.ne 5f
    cbz w21, 4f
    bl take_frame
    cbz w0, 4f
    bl draw
    bl update_ime
4:  mov w0, #1
    b 9f
5:  ldr w0, [x19, #S_SOCK]          // the browser has quit
    bl close
    mov w9, #-1
    str w9, [x19, #S_SOCK]
    ldr w0, [x19, #S_PID]
    mov x1, #0
    mov w2, #0
    bl waitpid
    ldr x0, [x19, #S_ACT]
    bl ANativeActivity_finish
    mov w0, #0
9:  end

// ---------------------------------------------------------------- keyboard

// Show the keyboard after a tap that leaves a text field focused; hide it when none is.
fn update_ime
    ldr w9, [x19, #S_MSG + 12]
    tbz w9, #0, 1f
    ldr w9, [x19, #S_TAPPED]
    cbz w9, 9f
    str wzr, [x19, #S_TAPPED]
    mov w9, #1
    str w9, [x19, #S_IME]
    mov w0, #1
    bl keyboard
    b 9f
1:  str wzr, [x19, #S_TAPPED]
    ldr w9, [x19, #S_IME]
    cbz w9, 9f
    str wzr, [x19, #S_IME]
    mov w0, #0
    bl keyboard
9:  end

// keyboard(w0 show). ANativeActivity_showSoftInput asks for its own view, which never has the
// input focus on current Android versions; the window's top view does.
fn keyboard
    mov w20, w0
    mov w1, #8
    jni JNI_PushLocalFrame
    adr_l x1, s_ime
    jni JNI_NewStringUTF
    mov x3, x0
    ldr x0, [x19, #S_ACT]
    ldr x0, [x0, #ACT_CLAZZ]
    adr_l x1, s_service
    adr_l x2, s_v_service
    bl jobject
    mov x21, x0
    bl decor_view
    cbz w20, 1f
    mov x3, x0
    mov x0, x21
    adr_l x1, s_show
    adr_l x2, s_v_show
    b 2f
1:  adr_l x1, s_token
    adr_l x2, s_v_token
    bl jobject
    mov x3, x0
    mov x0, x21
    adr_l x1, s_hide
    adr_l x2, s_v_hide
2:  mov x5, #0
    mov x4, #JNI_CallBooleanMethod
    bl jcall
    mov x1, #0
    jni JNI_PopLocalFrame
    end

// key_char(x20 AInputEvent) -> w0 character for the event's keyboard layout, or 0
fn key_char, 64
    mov x0, x20
    bl AInputEvent_getDeviceId
    str w0, [sp, #72]
    mov x0, x20
    bl AKeyEvent_getKeyCode
    mov w22, w0
    mov x0, x20
    bl AKeyEvent_getMetaState
    mov w9, #0x7000                 // without Ctrl, which would give no character
    bic w0, w0, w9
    str w0, [sp, #64]
    mov w1, #8
    jni JNI_PushLocalFrame
    adr_l x1, s_keyevent
    jni JNI_FindClass
    mov x21, x0
    mov x1, x0
    adr_l x2, s_init
    adr_l x3, s_keysig
    jni JNI_GetMethodID
    mov x2, x0
    mov x1, x21
    ldr w9, [sp, #64]
    ldr w10, [sp, #72]
    sub sp, sp, #32
    stp x9, x10, [sp]               // metaState, deviceId, scancode
    str xzr, [sp, #16]
    mov x3, #0
    mov x4, #0
    mov w5, #0
    mov w6, w22
    mov w7, #0
    jni JNI_NewObject
    add sp, sp, #32
    adr_l x1, s_getchar
    bl jint
    mov w20, w0
    mov x1, #0
    jni JNI_PopLocalFrame
    mov w0, w20
    end

// on_key(x20 AInputEvent) -> w0 = 1 if used
fn on_key
    mov x0, x20
    bl AKeyEvent_getAction
    mov w23, w0
    mov x0, x20
    bl AKeyEvent_getKeyCode
    mov w22, w0
    cmp w22, #4                     // BACK
    b.ne 2f
    ldr w9, [x19, #S_MSG + 12]
    tbz w9, #1, .Lkey_no            // nothing to go back to: Android closes the app
    cbz w23, .Lkey_yes
    bl clear_event
    mov w9, #EV_KEYPRESS
    str w9, [x19, #S_EV + EV_TYPE]
    mov w9, #UIKEY_LEFT
    mov w10, #MOD_ALT
    stp w9, w10, [x19, #S_EV + EV_KEY]
    bl send_event
    b .Lkey_yes
2:  adr_l x9, keymap
3:  ldrh w10, [x9], #4
    cbz w10, 4f
    cmp w10, w22
    b.ne 3b
    ldrh w21, [x9, #-2]
    b 5f
4:  bl key_char
    mov w21, w0
    sub w9, w0, #32
    cmp w9, #126 - 32
    b.hi .Lkey_no                   // volume keys and the like
5:  cbnz w23, .Lkey_yes             // act on "down" and its repeats
    bl clear_event
    mov x0, x20
    bl AKeyEvent_getMetaState
    and w9, w0, #1                  // META_SHIFT_ON
    tst w0, #0x1000                 // META_CTRL_ON
    orr w10, w9, #MOD_CTRL
    csel w9, w9, w10, eq
    tst w0, #0x10                   // META_ALT_LEFT_ON; the right one is AltGr
    orr w10, w9, #MOD_ALT
    csel w9, w9, w10, eq
    stp w21, w9, [x19, #S_EV + EV_KEY]
    mov w9, #EV_KEYPRESS
    str w9, [x19, #S_EV + EV_TYPE]
    bl send_event
.Lkey_yes:
    mov w0, #1
    b 9f
.Lkey_no:
    mov w0, #0
9:  end

// ---------------------------------------------------------------- touch

// send_pointer(w0 type, w1 button, w2 value for EV_H), position in w21, w22
send_pointer:
    stp x29, x30, [sp, #-16]!
    bl clear_event
    str w0, [x19, #S_EV + EV_TYPE]
    stp w21, w22, [x19, #S_EV + EV_X]
    str w1, [x19, #S_EV + EV_BUTTON]
    str w2, [x19, #S_EV + EV_H]
    bl send_event
    ldp x29, x30, [sp], #16
    ret

// on_motion(x20 AInputEvent) -> w0 = 1 if used
fn on_motion
    mov x0, x20
    bl AMotionEvent_getAction
    and w23, w0, #0xff
    mov x0, x20
    mov x1, #0
    bl AMotionEvent_getX
    fcvtzs w21, s0
    mov x0, x20
    mov x1, #0
    bl AMotionEvent_getY
    fcvtzs w22, s0
    ldr w9, [x19, #S_SCALE2]        // screen pixels to page pixels
    lsl w21, w21, #1
    sdiv w21, w21, w9
    lsl w22, w22, #1
    sdiv w22, w22, w9
    ldp w10, w11, [x19, #S_X]
    sub w21, w21, w10
    sub w22, w22, w11
    mov x0, x20
    bl AMotionEvent_getEventTime
    mov x24, x0
    cmp w23, #1
    b.lo .Ldown
    b.eq .Lup
    cmp w23, #2
    b.eq .Lmove
    cmp w23, #3                     // CANCEL
    b.eq .Lused
    cmp w23, #8                     // SCROLL: a mouse wheel
    b.eq .Lwheel
    mov w0, #0
    b 9f
.Ldown:
    stp w21, w22, [x19, #S_DOWNX]
    stp w22, wzr, [x19, #S_LASTY]
    str wzr, [x19, #S_VEL]
    str x24, [x19, #S_LASTT]
    mov w0, #EV_FLING               // a touch stops a page that is still moving
    mov w1, #0
    mov w2, #0
    bl send_pointer
    b .Lused
.Lmove:
    ldr w9, [x19, #S_MOVED]
    cbnz w9, 1f
    ldp w10, w11, [x19, #S_DOWNX]
    subs w10, w10, w21
    cneg w10, w10, mi
    subs w11, w11, w22
    cneg w11, w11, mi
    cmp w10, w11
    csel w10, w10, w11, hi
    cmp w10, #SLOP
    b.lo .Lused
    mov w9, #1
    str w9, [x19, #S_MOVED]
1:  ldr w9, [x19, #S_LASTY]
    subs w2, w9, w22
    b.eq .Lused
    str w22, [x19, #S_LASTY]
    ldr x10, [x19, #S_LASTT]        // speed in 1/256 pixel per 16 ms, averaged
    str x24, [x19, #S_LASTT]
    sub x10, x24, x10
    mov x11, #16960
    movk x11, #15, lsl #16          // 1000000
    cmp x10, x11
    csel x10, x10, x11, hi
    lsl x11, x11, #12               // 16 ms * 256
    sxtw x12, w2
    mul x12, x12, x11
    sdiv x12, x12, x10
    ldr w13, [x19, #S_VEL]
    add w13, w13, w12
    asr w13, w13, #1
    str w13, [x19, #S_VEL]
    mov w0, #EV_SCROLL
    mov w1, #0
    bl send_pointer
    b .Lused
.Lup:
    ldr w9, [x19, #S_MOVED]
    cbnz w9, 2f
    mov w9, #1
    str w9, [x19, #S_TAPPED]
    mov w0, #EV_MOUSE_DOWN
    mov w1, #1
    mov w2, #0
    bl send_pointer
    b .Lused
2:  ldr x10, [x19, #S_LASTT]        // held still before letting go: no fling
    sub x10, x24, x10
    mov x11, #50 << 20
    cmp x10, x11
    b.hi .Lused
    mov w0, #EV_FLING
    mov w1, #0
    ldr w2, [x19, #S_VEL]
    bl send_pointer
    b .Lused
.Lwheel:
    mov x0, x20
    mov w1, #9                      // AXIS_VSCROLL
    mov x2, #0
    bl AMotionEvent_getAxisValue
    fmov s1, #-16.0
    fmul s0, s0, s1
    fcvtzs w2, s0
    lsl w2, w2, #2
    mov w0, #EV_SCROLL
    mov w1, #0
    bl send_pointer
.Lused:
    mov w0, #1
9:  end

// on_input(fd, events, state) -> 1
fn on_input, 16
    mov x19, x2
1:  ldr x0, [x19, #S_QUEUE]
    cbz x0, 9f
    add x1, sp, #64
    bl AInputQueue_getEvent
    tbnz w0, #31, 9f
    ldr x20, [sp, #64]
    ldr x0, [x19, #S_QUEUE]
    mov x1, x20
    bl AInputQueue_preDispatchEvent // the keyboard sees keys first
    cbnz w0, 1b
    mov x0, x20
    bl AInputEvent_getType
    cmp w0, #1                      // AINPUT_EVENT_TYPE_KEY
    b.eq 2f
    cmp w0, #2                      // AINPUT_EVENT_TYPE_MOTION
    mov w0, #0
    b.ne 3f
    bl on_motion
    b 3f
2:  bl on_key
3:  mov w2, w0
    mov x1, x20
    ldr x0, [x19, #S_QUEUE]
    bl AInputQueue_finishEvent
    b 1b
9:  mov w0, #1
    end

// ---------------------------------------------------------------- activity callbacks

fn on_window_created                // (activity, window)
    ldr x19, [x0, #ACT_INSTANCE]
    str x1, [x19, #S_WINDOW]
    bl update_geometry
    bl set_buffers
    bl start_browser
    bl draw
    end

fn on_window_changed                // resized, redraw needed
    ldr x19, [x0, #ACT_INSTANCE]
    bl update_geometry
    bl draw
    end

fn on_window_destroyed
    ldr x19, [x0, #ACT_INSTANCE]
    str xzr, [x19, #S_WINDOW]
    end

fn on_content_rect                  // (activity, const ARect *)
    ldr x19, [x0, #ACT_INSTANCE]
    ldp x9, x10, [x1]
    stp x9, x10, [x19, #S_RECT]
    bl update_geometry
    ldr x9, [x19, #S_WINDOW]
    cbz x9, 9f
    bl start_browser
    bl draw
9:  end

fn on_queue_created                 // (activity, queue)
    ldr x19, [x0, #ACT_INSTANCE]
    str x1, [x19, #S_QUEUE]
    bl ALooper_forThread
    mov x1, x0
    ldr x0, [x19, #S_QUEUE]
    mov w2, #-2
    adr_l x3, on_input
    mov x4, x19
    bl AInputQueue_attachLooper
    end

fn on_queue_destroyed
    ldr x19, [x0, #ACT_INSTANCE]
    str xzr, [x19, #S_QUEUE]
    mov x0, x1
    bl AInputQueue_detachLooper
    end

fn on_destroy
    ldr x19, [x0, #ACT_INSTANCE]
    ldr w20, [x19, #S_SOCK]
    tbnz w20, #31, 1f
    bl ALooper_forThread
    mov w1, w20
    bl ALooper_removeFd
    mov w0, w20                     // the browser reads end of file and quits
    bl close
1:  ldr x0, [x19, #S_FRAMES]
    cbz x0, 2f
    ldr x1, =SHM_SIZE
    bl munmap
2:  mov x0, x19
    bl free
    end

.global ANativeActivity_onCreate
.type ANativeActivity_onCreate, %function
fn ANativeActivity_onCreate         // (activity, saved state, size)
    mov x20, x0
    mov x0, #1
    mov x1, #S_SIZE
    bl calloc
    mov x19, x0
    str x19, [x20, #ACT_INSTANCE]
    str x20, [x19, #S_ACT]
    mov w9, #-1
    str w9, [x19, #S_SOCK]
    mov w9, #2
    str w9, [x19, #S_MSG]
    ldr x9, [x20]
    adr_l x10, on_destroy
    str x10, [x9, #CB_DESTROY]
    adr_l x10, on_window_created
    str x10, [x9, #CB_WIN_CREATED]
    adr_l x10, on_window_changed
    str x10, [x9, #CB_WIN_RESIZED]
    str x10, [x9, #CB_WIN_REDRAW]
    adr_l x10, on_window_destroyed
    str x10, [x9, #CB_WIN_DESTROYED]
    adr_l x10, on_queue_created
    str x10, [x9, #CB_QUEUE_CREATED]
    adr_l x10, on_queue_destroyed
    str x10, [x9, #CB_QUEUE_DESTROYED]
    adr_l x10, on_content_rect
    str x10, [x9, #CB_CONTENT_RECT]

    bl AConfiguration_new           // scale: density / 210, in halves, at least 1
    mov x21, x0
    ldr x1, [x20, #ACT_ASSETS]
    bl AConfiguration_fromAssetManager
    mov x0, x21
    bl AConfiguration_getDensity
    lsl w9, w0, #1
    add w9, w9, #105
    mov w10, #210
    udiv w9, w9, w10
    mov w10, #2
    cmp w9, w10
    csel w9, w9, w10, hi
    cmp w9, #12                     // DENSITY_ANY and the like
    csel w9, w9, w10, ls
    str w9, [x19, #S_SCALE2]
    mov x0, x21
    bl AConfiguration_delete
    end
