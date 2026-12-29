// Shared by arm64/android.S (browser side) and arm64/android/host.S (app side).
.set MAX_DIM, 4096
.set FRAME_MAX, MAX_DIM * MAX_DIM * 4   // bytes of one frame in the memfd
.set SHM_CTL, FRAME_MAX * 3             // after the three frames:
.set CTL_FREE, 0                        // the frame neither side owns, plus CTL_NEW if unseen
.set CTL_NEW, 4
.set CTL_HDR, 16                        // 16 bytes per frame: width, height, FLAG_*, unused
.set SHM_SIZE, SHM_CTL + 0x4000
.set FLAG_TEXT, 1                       // a text field has the focus
.set FLAG_BACK, 2                       // the history has a previous page

// include/abi.inc
.set EV_TYPE, 0
.set EV_X, 4
.set EV_Y, 8
.set EV_KEY, 12
.set EV_MODS, 16
.set EV_BUTTON, 20
.set EV_W, 24
.set EV_H, 28
.set EV_SIZE, 32
.set EV_RESIZE, 2
.set EV_KEYPRESS, 3
.set EV_MOUSE_DOWN, 4
.set EV_SCROLL, 7                       // touch only: EV_H = pixels, positive is down
.set EV_FLING, 8                        // touch only: EV_H = 1/256 pixels per 16 ms
.set MOD_SHIFT, 1
.set MOD_CTRL, 2
.set MOD_ALT, 4
.set UIKEY_LEFT, 0x107
.set FB_PIXELS, 0
.set FB_WIDTH, 16
.set FB_STRIDE, 24
.set BS_X11, 336
.set BS_FOCUSED_NODE, 1588
.set BS_URL_FOCUSED, 1592
.set BS_URL_LEN, 1596
.set BS_HIST_POS, 1656
.set BS_URL_BUF, 1672
.set BS_DISPLAY_BACKEND, 3992
.set URL_MAX_LEN, 1024
.set BS_CONSOLE_FOCUSED, 3504
.set BS_FIND_OPEN, 3820
.set BS_STYLE_EDIT_FOCUSED, 4060

// swap_free own, new, addr, status: hand over frame \new, get the free one in \own
.macro swap_free own, new, addr, status
9999: ldaxr \own, [\addr]
    stlxr \status, \new, [\addr]
    cbnz \status, 9999b
.endm

.macro adr_l reg, sym
    adrp \reg, \sym
    add \reg, \reg, :lo12:\sym
.endm
