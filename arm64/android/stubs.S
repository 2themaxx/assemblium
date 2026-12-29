// stubs.S - names of the Android system library functions that host.S calls. Each block is
// linked into an empty shared library, so that building the app does not need the NDK.
.text
.macro names list:vararg
    .irp n, \list
    .global \n
    .type \n, %function
\n: ret
    .endr
.endm
.ifdef libandroid
    names ANativeWindow_getWidth, ANativeWindow_getHeight
    names ANativeWindow_setBuffersGeometry, ANativeWindow_lock, ANativeWindow_unlockAndPost
    names ANativeActivity_finish
    names ALooper_forThread, ALooper_addFd, ALooper_removeFd
    names AInputQueue_attachLooper, AInputQueue_detachLooper, AInputQueue_getEvent
    names AInputQueue_preDispatchEvent, AInputQueue_finishEvent
    names AInputEvent_getType, AInputEvent_getDeviceId
    names AKeyEvent_getAction, AKeyEvent_getKeyCode, AKeyEvent_getMetaState
    names AMotionEvent_getAction, AMotionEvent_getX, AMotionEvent_getY
    names AMotionEvent_getEventTime, AMotionEvent_getAxisValue
    names AConfiguration_new, AConfiguration_fromAssetManager
    names AConfiguration_getDensity, AConfiguration_delete
.endif
.ifdef libc
    names calloc, free, memcpy, memset, strlcpy, strlcat, strrchr, snprintf
    names open, close, dup2, fcntl, ftruncate, mmap, munmap, socketpair, send, recv
    names fork, execve, _exit, waitpid, __errno
    .data
    .global environ
    .type environ, %object
    .size environ, 8
environ: .quad 0
.endif
.ifdef libdl
    names dladdr
.endif
