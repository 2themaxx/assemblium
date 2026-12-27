; src/render/ttf.asm - Pure x86-64 TrueType (.ttf) Vector Font Rasterizer
; SFNT parser (head/maxp/cmap4/hhea/hmtx/loca/glyf simple+compound),
; quadratic Bezier flattener, 4x vertical supersampled AA scanline rasterizer,
; and 512-slot hash glyph cache. Zero FreeType, zero C, zero libc.

%include "syscall.inc"
%include "abi.inc"

extern sys_openat, sys_fstat, sys_mmap, sys_close
extern mem_alloc_pages, mem_zero

%define TTF_CACHE_SLOTS     512
%define TTF_SLOT_SIZE       8192
%define TTF_SLOT_HDR        32
%define TTF_SLOT_MAX_PIX    (TTF_SLOT_SIZE - TTF_SLOT_HDR)
%define TTF_SCRATCH_SIZE    (384 * 1024)
%define TTF_MAX_CONTOURS    512
%define TTF_MAX_POINTS      4096
%define TTF_MAX_EDGES       4096
%define TTF_MAX_ISECTS      256
%define TTF_BEZIER_STEPS    8

; Cache slot header layout (32 bytes)
%define TSLOT_CP            0       ; dword (-1 = empty)
%define TSLOT_PX            4       ; dword
%define TSLOT_ADV           8       ; dword
%define TSLOT_XOFF          12      ; dword (signed)
%define TSLOT_YOFF          16      ; dword (signed)
%define TSLOT_W             20      ; dword
%define TSLOT_H             24      ; dword
%define TSLOT_PAD           28      ; dword
%define TSLOT_BITMAP        32      ; u8 alpha[w*h]

; Scratch buffer offsets (total 384 KB)
%define SCR_ENDPTS          0                   ; 512 * 2 = 1024 B
%define SCR_FLAGS           2048                ; 4096 * 1 = 4096 B
%define SCR_PTS_X           8192                ; 4096 * 8 = 32768 B (double)
%define SCR_PTS_Y           40960               ; 4096 * 8 = 32768 B (double)
%define SCR_RAW_X           73728               ; 4096 * 4 = 16384 B (i32)
%define SCR_RAW_Y           90112               ; 4096 * 4 = 16384 B (i32)
%define SCR_EDGES           114688              ; 4096 * 32 = 131072 B (4 doubles)
%define SCR_EDGE_DIR        245760              ; 4096 * 1 = 4096 B (i8: +1/-1)
%define SCR_ISECT_X         253952              ; 256 * 8 = 2048 B (double)
%define SCR_ISECT_DIR       256000              ; 256 * 4 = 1024 B (i32)
%define SCR_COV             258048              ; 128 * 8 = 1024 B (double)

; Transform struct (48 bytes): 6 doubles (m00, m01, m10, m11, tx, ty)
%define XF_M00              0
%define XF_M01              8
%define XF_M10              16
%define XF_M11              24
%define XF_TX               32
%define XF_TY               40
%define XF_SIZE             48

section .rodata
align 8
ttf_default_path:   db "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 0
ttf_dbl_half:       dq 0.5
ttf_dbl_quarter:    dq 0.25
ttf_dbl_one:        dq 1.0
ttf_dbl_255:        dq 255.0
ttf_dbl_inv16384:   dq 0.00006103515625         ; 1.0 / 16384.0
ttf_dbl_inv8:       dq 0.125                    ; 1.0 / 8.0
ttf_dbl_eps:        dq 0.000001
ttf_sub_offsets:    dq 0.125, 0.375, 0.625, 0.875

section .bss
align 8
g_ttf_active:       resd 1
g_ttf_units_per_em: resd 1
g_ttf_loca_fmt:     resd 1
g_ttf_num_glyphs:   resd 1
g_ttf_ascent:       resd 1
g_ttf_descent:      resd 1
g_ttf_num_hmetrics: resd 1
g_ttf_cmap4_segs:   resd 1

g_ttf_data:         resq 1
g_ttf_size:         resq 1
g_ttf_cmap4_ptr:    resq 1
g_ttf_hmtx_ptr:     resq 1
g_ttf_hmtx_len:     resq 1
g_ttf_loca_ptr:     resq 1
g_ttf_loca_len:     resq 1
g_ttf_glyf_ptr:     resq 1
g_ttf_glyf_len:     resq 1
g_ttf_cache_ptr:    resq 1
g_ttf_scratch_ptr:  resq 1

g_ttf_cache_hits:   resq 1
g_ttf_cache_misses: resq 1

; Rasterizer working state (single-threaded main renderer)
g_ttf_edge_cnt:     resd 1
g_ttf_bbox_valid:   resd 1
g_ttf_min_x:        resq 1
g_ttf_max_x:        resq 1
g_ttf_min_y:        resq 1
g_ttf_max_y:        resq 1

section .text

global ttf_init, ttf_load_memory, ttf_is_active, ttf_get_cache_stats
global ttf_measure_char, ttf_measure_text, ttf_draw_char
global g_ttf_cache_hits, g_ttf_cache_misses

; ============================================================================
; Internal helper: _ttf_map_byte(edi=raw_byte) -> eax=unicode_codepoint
; Maps internal Latin-1 / CP1252 DOM bytes to BMP Unicode codepoints.
; ============================================================================
_ttf_map_byte:
    and edi, 0xFF
    cmp edi, 0x20
    jb .sp
    cmp edi, 0x7E
    jbe .direct
    cmp edi, 0xA0
    jae .direct
    cmp edi, 0x80
    je .euro
    cmp edi, 0x95
    je .bullet
    cmp edi, 0x96
    je .ndash
    cmp edi, 0x97
    je .mdash
.sp:
    mov eax, 0x20
    ret
.direct:
    mov eax, edi
    ret
.euro:
    mov eax, 0x20AC
    ret
.bullet:
    mov eax, 0x2022
    ret
.ndash:
    mov eax, 0x2013
    ret
.mdash:
    mov eax, 0x2014
    ret

; ============================================================================
; Internal helper: _ttf_floor(xmm0=val) -> eax (int32 floor)
; ============================================================================
_ttf_floor:
    cvttsd2si eax, xmm0
    cvtsi2sd xmm1, eax
    ucomisd xmm1, xmm0
    jbe .ok
    dec eax
.ok:
    ret

; ============================================================================
; Internal helper: _ttf_ceil(xmm0=val) -> eax (int32 ceil)
; ============================================================================
_ttf_ceil:
    cvttsd2si eax, xmm0
    cvtsi2sd xmm1, eax
    ucomisd xmm1, xmm0
    jae .ok
    inc eax
.ok:
    ret

; ============================================================================
; ttf_is_active() -> eax (1 if loaded, 0 otherwise)
; ============================================================================
ttf_is_active:
    mov eax, [rel g_ttf_active]
    ret

; ============================================================================
; ttf_get_cache_stats(rdi=hits_out, rsi=misses_out)
; ============================================================================
ttf_get_cache_stats:
    test rdi, rdi
    jz .no_h
    mov rax, [rel g_ttf_cache_hits]
    mov [rdi], rax
.no_h:
    test rsi, rsi
    jz .done
    mov rax, [rel g_ttf_cache_misses]
    mov [rsi], rax
.done:
    ret

; ============================================================================
; ttf_load_memory(rdi=sfnt_ptr, rsi=sfnt_len) -> rax=1 if loaded, 0 on error
; Parses an in-memory SFNT (.ttf) buffer (used by both ttf_init and woff_load),
; updates active font tables, and clears the 512-slot glyph cache.
; ============================================================================
ttf_load_memory:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 120                ; 6 pushes + ret + 120 = 176 (16-byte aligned!)

    ; Locals on stack (so failures never clobber an active font!):
    ; [rsp + 0]   = head_ptr
    ; [rsp + 8]   = maxp_ptr
    ; [rsp + 16]  = cmap_ptr
    ; [rsp + 24]  = hhea_ptr
    ; [rsp + 32]  = cmap_len
    ; [rsp + 40]  = hmtx_ptr
    ; [rsp + 48]  = hmtx_len
    ; [rsp + 56]  = loca_ptr
    ; [rsp + 64]  = loca_len
    ; [rsp + 72]  = glyf_ptr
    ; [rsp + 80]  = glyf_len
    ; [rsp + 88]  = units_per_em (d) / loca_fmt (d)
    ; [rsp + 96]  = num_glyphs (d) / num_hmetrics (d)
    ; [rsp + 104] = ascent (d) / descent (d)

    mov rbx, rdi                ; font_base
    mov r13, rsi                ; font_size
    test rbx, rbx
    jz .fail
    cmp r13, 64
    jb .fail
    cmp r13, (32 * 1024 * 1024)
    ja .fail

    ; Validate SFNT offset table: numTables at +4 (BE)
    movzx r14d, word [rbx + 4]
    rol r14w, 8                 ; big-endian u16 -> host
    test r14d, r14d
    jz .fail
    cmp r14d, 256
    ja .fail
    mov eax, r14d
    shl eax, 4
    add eax, 12
    cmp rax, r13
    ja .fail

    ; Clear local table pointers
    xor eax, eax
    mov [rsp + 0], rax
    mov [rsp + 8], rax
    mov [rsp + 16], rax
    mov [rsp + 24], rax
    mov [rsp + 32], rax
    mov [rsp + 40], rax
    mov [rsp + 48], rax
    mov [rsp + 56], rax
    mov [rsp + 64], rax
    mov [rsp + 72], rax
    mov [rsp + 80], rax

    ; Scan SFNT table directory
    xor ecx, ecx                ; i = 0
.dir_loop:
    cmp ecx, r14d
    jae .dir_done
    mov eax, ecx
    shl eax, 4
    lea r8, [rbx + rax + 12]    ; table record
    mov r9d, [r8]               ; 4-byte ASCII tag (in memory order)
    mov r10d, [r8 + 8]
    bswap r10d                  ; offset
    mov r11d, [r8 + 12]
    bswap r11d                  ; length

    ; Bounds check offset + length <= file_size
    lea rax, [r10 + r11]
    cmp rax, r13
    ja .dir_next
    lea rdx, [rbx + r10]        ; table_ptr

    cmp r9d, 'head'
    je .t_head
    cmp r9d, 'maxp'
    je .t_maxp
    cmp r9d, 'cmap'
    je .t_cmap
    cmp r9d, 'hhea'
    je .t_hhea
    cmp r9d, 'hmtx'
    je .t_hmtx
    cmp r9d, 'loca'
    je .t_loca
    cmp r9d, 'glyf'
    je .t_glyf
    jmp .dir_next

.t_head:
    cmp r11d, 54
    jb .dir_next
    mov [rsp + 0], rdx
    jmp .dir_next
.t_maxp:
    cmp r11d, 6
    jb .dir_next
    mov [rsp + 8], rdx
    jmp .dir_next
.t_cmap:
    cmp r11d, 12
    jb .dir_next
    mov [rsp + 16], rdx
    mov [rsp + 32], r11
    jmp .dir_next
.t_hhea:
    cmp r11d, 36
    jb .dir_next
    mov [rsp + 24], rdx
    jmp .dir_next
.t_hmtx:
    mov [rsp + 40], rdx
    mov [rsp + 48], r11
    jmp .dir_next
.t_loca:
    mov [rsp + 56], rdx
    mov [rsp + 64], r11
    jmp .dir_next
.t_glyf:
    mov [rsp + 72], rdx
    mov [rsp + 80], r11
.dir_next:
    inc ecx
    jmp .dir_loop

.dir_done:
    ; Verify all 7 required tables were located
    cmp qword [rsp + 0], 0
    je .fail
    cmp qword [rsp + 8], 0
    je .fail
    cmp qword [rsp + 16], 0
    je .fail
    cmp qword [rsp + 24], 0
    je .fail
    cmp qword [rsp + 40], 0
    je .fail
    cmp qword [rsp + 56], 0
    je .fail
    cmp qword [rsp + 72], 0
    je .fail

    ; Parse head: unitsPerEm (+18 u16 BE), indexToLocFormat (+50 i16 BE)
    mov r8, [rsp + 0]
    movzx eax, word [r8 + 18]
    rol ax, 8
    test eax, eax
    jz .fail
    mov [rsp + 88], eax
    movzx eax, word [r8 + 50]
    rol ax, 8
    movsx eax, ax
    mov [rsp + 92], eax

    ; Parse maxp: numGlyphs (+4 u16 BE)
    mov r8, [rsp + 8]
    movzx eax, word [r8 + 4]
    rol ax, 8
    test eax, eax
    jz .fail
    mov [rsp + 96], eax

    ; Parse hhea: ascent (+4 i16 BE), descent (+6 i16 BE), numberOfHMetrics (+34 u16 BE)
    mov r8, [rsp + 24]
    movzx eax, word [r8 + 4]
    rol ax, 8
    movsx eax, ax
    mov [rsp + 104], eax
    movzx eax, word [r8 + 6]
    rol ax, 8
    movsx eax, ax
    mov [rsp + 108], eax
    movzx eax, word [r8 + 34]
    rol ax, 8
    test eax, eax
    jz .fail
    mov [rsp + 100], eax

    ; Parse cmap: locate format 4 Unicode BMP subtable
    mov r8, [rsp + 16]          ; cmap_ptr
    mov r9, [rsp + 32]          ; cmap_len
    movzx r10d, word [r8 + 2]
    rol r10w, 8                 ; numSubtables
    xor ecx, ecx
    xor r15, r15                ; chosen subtable ptr
.cmap_loop:
    cmp ecx, r10d
    jae .cmap_done
    lea rax, [rcx * 8 + 12]
    cmp rax, r9
    ja .cmap_done
    lea rdx, [r8 + rcx * 8 + 4]
    movzx eax, word [rdx]
    rol ax, 8                   ; platformID
    movzx esi, word [rdx + 2]
    rol si, 8                   ; encodingID
    mov edi, [rdx + 4]
    bswap edi                   ; subtable offset
    lea r11, [rdi + 16]
    cmp r11, r9
    ja .cmap_next
    lea r11, [r8 + rdi]         ; subtable ptr
    movzx r12d, word [r11]
    rol r12w, 8                 ; format
    cmp r12d, 4
    jne .cmap_next
    cmp eax, 3
    jne .cmap_chk0
    cmp esi, 1
    jne .cmap_next
    mov r15, r11
    jmp .cmap_done
.cmap_chk0:
    test eax, eax
    jnz .cmap_next
    test r15, r15
    jnz .cmap_next
    mov r15, r11
.cmap_next:
    inc ecx
    jmp .cmap_loop

.cmap_done:
    test r15, r15
    jz .fail
    movzx r12d, word [r15 + 6]
    rol r12w, 8                 ; segCountX2
    shr r12d, 1                 ; segCount
    test r12d, r12d
    jz .fail

    ; Ensure glyph cache is allocated (reuse if already allocated!)
    mov rax, [rel g_ttf_cache_ptr]
    test rax, rax
    jnz .have_cache
    mov rdi, TTF_CACHE_SLOTS * TTF_SLOT_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_ttf_cache_ptr], rax
.have_cache:
    ; Clear all 512 cache slots (TSLOT_CP = -1) so new web font glyphs rasterize fresh
    mov rdx, rax
    mov ecx, TTF_CACHE_SLOTS
.init_cache:
    mov dword [rdx + TSLOT_CP], -1
    add rdx, TTF_SLOT_SIZE
    dec ecx
    jnz .init_cache

    ; Ensure rasterizer scratch buffer is allocated
    cmp qword [rel g_ttf_scratch_ptr], 0
    jne .commit
    mov rdi, TTF_SCRATCH_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_ttf_scratch_ptr], rax

.commit:
    mov [rel g_ttf_data], rbx
    mov [rel g_ttf_size], r13
    mov [rel g_ttf_cmap4_ptr], r15
    mov [rel g_ttf_cmap4_segs], r12d
    mov rax, [rsp + 40]
    mov [rel g_ttf_hmtx_ptr], rax
    mov rax, [rsp + 48]
    mov [rel g_ttf_hmtx_len], rax
    mov rax, [rsp + 56]
    mov [rel g_ttf_loca_ptr], rax
    mov rax, [rsp + 64]
    mov [rel g_ttf_loca_len], rax
    mov rax, [rsp + 72]
    mov [rel g_ttf_glyf_ptr], rax
    mov rax, [rsp + 80]
    mov [rel g_ttf_glyf_len], rax
    mov eax, [rsp + 88]
    mov [rel g_ttf_units_per_em], eax
    mov eax, [rsp + 92]
    mov [rel g_ttf_loca_fmt], eax
    mov eax, [rsp + 96]
    mov [rel g_ttf_num_glyphs], eax
    mov eax, [rsp + 100]
    mov [rel g_ttf_num_hmetrics], eax
    mov eax, [rsp + 104]
    mov [rel g_ttf_ascent], eax
    mov eax, [rsp + 108]
    mov [rel g_ttf_descent], eax

    mov qword [rel g_ttf_cache_hits], 0
    mov qword [rel g_ttf_cache_misses], 0
    mov dword [rel g_ttf_active], 1

    mov eax, 1
    jmp .epilogue

.fail:
    xor eax, eax
.epilogue:
    add rsp, 120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; ttf_init(rdi=path_cstr_or_null) -> rax=1 if loaded, 0 if unavailable
; ============================================================================
ttf_init:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 152                ; stat buf (144) + align (4 pushes+ret+152=192)

    ; If already active, return 1
    cmp dword [rel g_ttf_active], 0
    jne .ret_one

    mov rsi, rdi
    test rsi, rsi
    jnz .have_path
    lea rsi, [rel ttf_default_path]
.have_path:
    mov edi, AT_FDCWD
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .fail
    mov r12d, eax               ; fd

    ; fstat(fd, stat_buf)
    mov edi, r12d
    mov rsi, rsp                ; stat_buf[144]
    call sys_fstat
    test rax, rax
    js .fail_close

    mov r13, [rsp + STAT_ST_SIZE]
    cmp r13, 64
    jb .fail_close
    cmp r13, (32 * 1024 * 1024)
    ja .fail_close

    ; mmap(NULL, size, PROT_READ, MAP_PRIVATE, fd, 0)
    xor edi, edi
    mov rsi, r13
    mov edx, PROT_READ
    mov ecx, MAP_PRIVATE
    mov r8d, r12d
    xor r9d, r9d
    call sys_mmap
    push rax
    mov edi, r12d
    call sys_close
    pop rax
    cmp rax, -4096
    jae .fail

    mov rdi, rax
    mov rsi, r13
    call ttf_load_memory
    jmp .epilogue

.ret_one:
    mov eax, 1
    jmp .epilogue

.fail_close:
    mov edi, r12d
    call sys_close
.fail:
    xor eax, eax
.epilogue:
    add rsp, 152
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: _ttf_find_glyph(edi=codepoint) -> eax=glyph_id (0 if missing)
; Binary/linear search over cmap format 4 segments.
; ============================================================================
_ttf_find_glyph:
    cmp edi, 0xFFFF
    ja .notdef
    mov r8, [rel g_ttf_cmap4_ptr]
    test r8, r8
    jz .notdef
    mov r9d, [rel g_ttf_cmap4_segs]
    mov r10d, r9d
    shl r10d, 1                 ; segCountX2

    lea r11, [r8 + 14]          ; endCode[]
    xor ecx, ecx                ; i = 0
.seg_loop:
    cmp ecx, r9d
    jae .notdef
    movzx eax, word [r11 + rcx * 2]
    rol ax, 8                   ; endCode[i]
    cmp edi, eax
    jbe .found_seg
    inc ecx
    jmp .seg_loop

.found_seg:
    ; startCode[i] is at r11 + segCountX2 + 2 + i*2
    lea rdx, [r11 + r10 + 2]
    movzx eax, word [rdx + rcx * 2]
    rol ax, 8                   ; startCode[i]
    cmp edi, eax
    jb .notdef
    mov esi, eax                ; save startCode[i]

    ; idDelta[i] is at rdx + segCountX2 + i*2
    lea rdx, [rdx + r10]
    movzx r8d, word [rdx + rcx * 2]
    rol r8w, 8                  ; idDelta[i] (u16, mod 65536)

    ; idRangeOffset[i] is at rdx + segCountX2 + i*2
    lea rdx, [rdx + r10]
    lea r11, [rdx + rcx * 2]    ; &idRangeOffset[i]
    movzx eax, word [r11]
    rol ax, 8                   ; ro
    test eax, eax
    jnz .indirect

    lea eax, [edi + r8d]
    and eax, 0xFFFF
    cmp eax, [rel g_ttf_num_glyphs]
    jae .notdef
    ret

.indirect:
    ; glyphId ptr = &idRangeOffset[i] + ro + 2 * (cp - startCode[i])
    mov edx, edi
    sub edx, esi
    lea r11, [r11 + rax]
    movzx eax, word [r11 + rdx * 2]
    rol ax, 8
    test eax, eax
    jz .notdef
    add eax, r8d
    and eax, 0xFFFF
    cmp eax, [rel g_ttf_num_glyphs]
    jae .notdef
    ret

.notdef:
    xor eax, eax
    ret

; ============================================================================
; Internal: _ttf_glyph_advance_px(edi=glyph_id, esi=px_size) -> eax=adv_px
; ============================================================================
_ttf_glyph_advance_px:
    mov r8, [rel g_ttf_hmtx_ptr]
    mov ecx, [rel g_ttf_num_hmetrics]
    cmp edi, ecx
    jb .idx_ok
    lea edi, [ecx - 1]
.idx_ok:
    movzx eax, word [r8 + rdi * 4]
    rol ax, 8                   ; advanceWidth (font units)
    test eax, eax
    jz .zero
    imul eax, esi
    mov ecx, [rel g_ttf_units_per_em]
    mov edx, ecx
    shr edx, 1
    add eax, edx                ; + unitsPerEm / 2 (round)
    xor edx, edx
    div ecx
    test eax, eax
    jnz .done
    mov eax, 1
.done:
    ret
.zero:
    xor eax, eax
    ret

; ============================================================================
; Internal: _ttf_clamp_px(edi=px_size) -> eax (clamped to 10..72)
; ============================================================================
_ttf_clamp_px:
    mov eax, edi
    cmp eax, 10
    jge .hi
    mov eax, 10
.hi:
    cmp eax, 72
    jle .ok
    mov eax, 72
.ok:
    ret

; ============================================================================
; Internal: _ttf_emit_edge(xmm0=x0, xmm1=y0, xmm2=x1, xmm3=y1)
; Appends a non-horizontal edge (normalized so y0 < y1) to SCR_EDGES and
; updates g_ttf_min/max_x/y bounding box.
; ============================================================================
_ttf_emit_edge:
    ; Update bounding box for both endpoints regardless of horizontal
    cmp dword [rel g_ttf_bbox_valid], 0
    jne .bb_upd
    movsd [rel g_ttf_min_x], xmm0
    movsd [rel g_ttf_max_x], xmm0
    movsd [rel g_ttf_min_y], xmm1
    movsd [rel g_ttf_max_y], xmm1
    mov dword [rel g_ttf_bbox_valid], 1
.bb_upd:
    movsd xmm4, [rel g_ttf_min_x]
    minsd xmm4, xmm0
    minsd xmm4, xmm2
    movsd [rel g_ttf_min_x], xmm4
    movsd xmm4, [rel g_ttf_max_x]
    maxsd xmm4, xmm0
    maxsd xmm4, xmm2
    movsd [rel g_ttf_max_x], xmm4
    movsd xmm4, [rel g_ttf_min_y]
    minsd xmm4, xmm1
    minsd xmm4, xmm3
    movsd [rel g_ttf_min_y], xmm4
    movsd xmm4, [rel g_ttf_max_y]
    maxsd xmm4, xmm1
    maxsd xmm4, xmm3
    movsd [rel g_ttf_max_y], xmm4

    ; Skip near-horizontal segments (|y1 - y0| < eps)
    movsd xmm4, xmm3
    subsd xmm4, xmm1
    ; Check y0 == y1
    ucomisd xmm1, xmm3
    je .done

    mov eax, [rel g_ttf_edge_cnt]
    cmp eax, TTF_MAX_EDGES
    jae .done

    ; Normalize so y0 < y1, dir = +1 if original y1 > y0 else -1
    mov cl, 1
    ucomisd xmm3, xmm1
    ja .store
    mov cl, -1
    ; Swap (xmm0, xmm1) <-> (xmm2, xmm3)
    movapd xmm4, xmm0
    movapd xmm0, xmm2
    movapd xmm2, xmm4
    movapd xmm4, xmm1
    movapd xmm1, xmm3
    movapd xmm3, xmm4

.store:
    mov r8, [rel g_ttf_scratch_ptr]
    movsxd rdx, eax
    mov [r8 + SCR_EDGE_DIR + rdx], cl
    shl rdx, 5                  ; * 32
    lea r9, [r8 + SCR_EDGES + rdx]
    movsd [r9], xmm0
    movsd [r9 + 8], xmm1
    movsd [r9 + 16], xmm2
    movsd [r9 + 24], xmm3
    inc eax
    mov [rel g_ttf_edge_cnt], eax
.done:
    ret

; ============================================================================
; Internal: _ttf_flatten_quad(xmm0=x0, xmm1=y0, xmm2=cx, xmm3=cy, xmm4=x2, xmm5=y2)
; Flattens quadratic Bezier into TTF_BEZIER_STEPS (8) line segments.
; ============================================================================
_ttf_flatten_quad:
    sub rsp, 88                 ; save 6 doubles + prev_x, prev_y + step (aligned)
    movsd [rsp], xmm0           ; x0
    movsd [rsp + 8], xmm1       ; y0
    movsd [rsp + 16], xmm2      ; cx
    movsd [rsp + 24], xmm3      ; cy
    movsd [rsp + 32], xmm4      ; x2
    movsd [rsp + 40], xmm5      ; y2
    movsd [rsp + 48], xmm0      ; prev_x = x0
    movsd [rsp + 56], xmm1      ; prev_y = y0
    mov dword [rsp + 64], 1     ; step = 1..TTF_BEZIER_STEPS

.qloop:
    mov eax, [rsp + 64]
    cmp eax, TTF_BEZIER_STEPS
    jg .done

    ; t = step / 8.0, u = 1.0 - t
    cvtsi2sd xmm6, eax
    mulsd xmm6, [rel ttf_dbl_inv8]  ; t
    movsd xmm7, [rel ttf_dbl_one]
    subsd xmm7, xmm6                ; u = 1 - t

    ; B(t) = u*u*P0 + 2*u*t*C + t*t*P2
    movsd xmm8, xmm7
    mulsd xmm8, xmm7                ; u^2
    movsd xmm9, xmm7
    mulsd xmm9, xmm6
    addsd xmm9, xmm9                ; 2*u*t
    movsd xmm10, xmm6
    mulsd xmm10, xmm6               ; t^2

    ; nx = u^2*x0 + 2ut*cx + t^2*x2
    movsd xmm2, [rsp]
    mulsd xmm2, xmm8
    movsd xmm0, [rsp + 16]
    mulsd xmm0, xmm9
    addsd xmm2, xmm0
    movsd xmm0, [rsp + 32]
    mulsd xmm0, xmm10
    addsd xmm2, xmm0                ; nx

    ; ny = u^2*y0 + 2ut*cy + t^2*y2
    movsd xmm3, [rsp + 8]
    mulsd xmm3, xmm8
    movsd xmm1, [rsp + 24]
    mulsd xmm1, xmm9
    addsd xmm3, xmm1
    movsd xmm1, [rsp + 40]
    mulsd xmm1, xmm10
    addsd xmm3, xmm1                ; ny

    movsd [rsp + 72], xmm2          ; save nx
    movsd [rsp + 80], xmm3          ; save ny

    movsd xmm0, [rsp + 48]          ; prev_x
    movsd xmm1, [rsp + 56]          ; prev_y
    call _ttf_emit_edge

    movsd xmm2, [rsp + 72]
    movsd xmm3, [rsp + 80]
    movsd [rsp + 48], xmm2
    movsd [rsp + 56], xmm3

    inc dword [rsp + 64]
    jmp .qloop

.done:
    add rsp, 88
    ret

; ============================================================================
; Internal: _ttf_collect_glyph(edi=glyph_id, rsi=xform_ptr, edx=depth)
; Extracts simple or compound glyph contours, transforms points via xform_ptr,
; flattens quadratic Beziers, and appends edges to SCR_EDGES.
; ============================================================================
_ttf_collect_glyph:
    cmp edx, 4
    jge .ret_now
    cmp edi, [rel g_ttf_num_glyphs]
    jae .ret_now

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 152                ; 6 pushes + ret + 152 = 208 (16-byte aligned!)

    ; Locals:
    ; [rbp - 48]  = xform_ptr
    ; [rbp - 52]  = depth
    ; [rbp - 56]  = num_contours
    ; [rbp - 60]  = num_points
    ; [rbp - 64]  = contour_idx
    ; [rbp - 68]  = c_start
    ; [rbp - 72]  = c_end
    ; [rbp - 76]  = has_off
    ; [rbp - 88]  = start_x (double)
    ; [rbp - 96]  = start_y (double)
    ; [rbp - 104] = cur_x (double)
    ; [rbp - 112] = cur_y (double)
    ; [rbp - 120] = ctrl_x (double)
    ; [rbp - 128] = ctrl_y (double)
    ; [rbp - 176] = child_xform (48 bytes: rbp-176 .. rbp-129)
    mov [rbp - 48], rsi
    mov [rbp - 52], edx

    ; Lookup glyph offset in loca
    mov r8, [rel g_ttf_loca_ptr]
    cmp dword [rel g_ttf_loca_fmt], 0
    jne .loca32
    ; 16-bit loca: offset = u16_be * 2
    lea eax, [edi + 1]
    shl eax, 1
    cmp rax, [rel g_ttf_loca_len]
    jae .done
    movzx r9d, word [r8 + rdi * 2]
    rol r9w, 8
    shl r9d, 1
    movzx r10d, word [r8 + rdi * 2 + 2]
    rol r10w, 8
    shl r10d, 1
    jmp .loca_ok
.loca32:
    lea eax, [edi + 1]
    shl eax, 2
    cmp rax, [rel g_ttf_loca_len]
    jae .done
    mov r9d, [r8 + rdi * 4]
    bswap r9d
    mov r10d, [r8 + rdi * 4 + 4]
    bswap r10d

.loca_ok:
    cmp r9d, r10d
    jae .done                   ; empty glyph (space etc.)
    mov rax, [rel g_ttf_glyf_len]
    cmp r10, rax
    ja .done
    mov r11d, r10d
    sub r11d, r9d               ; glyph_byte_len
    cmp r11d, 10
    jb .done

    mov r12, [rel g_ttf_glyf_ptr]
    add r12, r9                 ; glyph_ptr
    lea r13, [r12 + r11]        ; glyph_end

    movzx eax, word [r12]
    rol ax, 8
    movsx eax, ax               ; numberOfContours
    test eax, eax
    jz .done
    js .compound_glyph

    ; ========================================================================
    ; Simple Glyph (numberOfContours > 0)
    ; ========================================================================
    cmp eax, TTF_MAX_CONTOURS
    jg .done
    mov [rbp - 56], eax         ; num_contours
    mov rbx, [rel g_ttf_scratch_ptr]

    ; Read endPtsOfContours[0..num_contours-1]
    lea r14, [r12 + 10]         ; cursor
    mov ecx, eax
    shl ecx, 1
    lea rdx, [r14 + rcx + 2]
    cmp rdx, r13
    ja .done

    xor ecx, ecx
    xor r15d, r15d              ; last_end
.read_endpts:
    cmp ecx, [rbp - 56]
    jae .endpts_done
    movzx edx, word [r14]
    rol dx, 8
    mov [rbx + SCR_ENDPTS + rcx * 2], dx
    mov r15d, edx
    add r14, 2
    inc ecx
    jmp .read_endpts
.endpts_done:
    inc r15d                    ; num_points = last_end + 1
    cmp r15d, TTF_MAX_POINTS
    jg .done
    mov [rbp - 60], r15d        ; num_points

    ; Skip instructions: instructionLength (u16 BE)
    movzx eax, word [r14]
    rol ax, 8
    add r14, 2
    add r14, rax
    cmp r14, r13
    ja .done

    ; Read flags[num_points] with REPEAT bit (0x08)
    xor ecx, ecx                ; pt_idx
.read_flags:
    cmp ecx, r15d
    jae .flags_done
    cmp r14, r13
    jae .done
    movzx eax, byte [r14]
    inc r14
    mov [rbx + SCR_FLAGS + rcx], al
    inc ecx
    test al, 0x08
    jz .read_flags
    cmp r14, r13
    jae .done
    movzx edx, byte [r14]       ; repeat count
    inc r14
.rep_flag:
    test edx, edx
    jz .read_flags
    cmp ecx, r15d
    jae .flags_done
    mov [rbx + SCR_FLAGS + rcx], al
    inc ecx
    dec edx
    jmp .rep_flag
.flags_done:

    ; Read xCoords (delta-encoded -> SCR_RAW_X)
    xor ecx, ecx
    xor r8d, r8d                ; cur_x = 0
.read_x:
    cmp ecx, r15d
    jae .x_done
    movzx eax, byte [rbx + SCR_FLAGS + rcx]
    test al, 0x02               ; X_SHORT_VECTOR
    jnz .x_short
    test al, 0x10               ; X_IS_SAME
    jnz .x_store
    ; Signed 16-bit BE delta
    lea rdx, [r14 + 2]
    cmp rdx, r13
    ja .done
    movzx edx, word [r14]
    rol dx, 8
    movsx edx, dx
    add r8d, edx
    add r14, 2
    jmp .x_store
.x_short:
    cmp r14, r13
    jae .done
    movzx edx, byte [r14]
    inc r14
    test al, 0x10               ; positive if set
    jnz .x_pos
    neg edx
.x_pos:
    add r8d, edx
.x_store:
    mov [rbx + SCR_RAW_X + rcx * 4], r8d
    inc ecx
    jmp .read_x
.x_done:

    ; Read yCoords (delta-encoded -> SCR_RAW_Y)
    xor ecx, ecx
    xor r8d, r8d                ; cur_y = 0
.read_y:
    cmp ecx, r15d
    jae .y_done
    movzx eax, byte [rbx + SCR_FLAGS + rcx]
    test al, 0x04               ; Y_SHORT_VECTOR
    jnz .y_short
    test al, 0x20               ; Y_IS_SAME
    jnz .y_store
    lea rdx, [r14 + 2]
    cmp rdx, r13
    ja .done
    movzx edx, word [r14]
    rol dx, 8
    movsx edx, dx
    add r8d, edx
    add r14, 2
    jmp .y_store
.y_short:
    cmp r14, r13
    jae .done
    movzx edx, byte [r14]
    inc r14
    test al, 0x20
    jnz .y_pos
    neg edx
.y_pos:
    add r8d, edx
.y_store:
    mov [rbx + SCR_RAW_Y + rcx * 4], r8d
    inc ecx
    jmp .read_y
.y_done:

    ; Transform all points (RAW_X, RAW_Y) via xform -> (SCR_PTS_X, SCR_PTS_Y)
    mov r9, [rbp - 48]          ; xform_ptr
    movsd xmm4, [r9 + XF_M00]
    movsd xmm5, [r9 + XF_M01]
    movsd xmm6, [r9 + XF_M10]
    movsd xmm7, [r9 + XF_M11]
    movsd xmm8, [r9 + XF_TX]
    movsd xmm9, [r9 + XF_TY]
    xor ecx, ecx
.xform_pts:
    cmp ecx, r15d
    jae .contours_init
    cvtsi2sd xmm0, dword [rbx + SCR_RAW_X + rcx * 4]
    cvtsi2sd xmm1, dword [rbx + SCR_RAW_Y + rcx * 4]
    movsd xmm2, xmm0
    mulsd xmm2, xmm4
    movsd xmm3, xmm1
    mulsd xmm3, xmm5
    addsd xmm2, xmm3
    addsd xmm2, xmm8
    movsd [rbx + SCR_PTS_X + rcx * 8], xmm2
    mulsd xmm0, xmm6
    mulsd xmm1, xmm7
    addsd xmm0, xmm1
    addsd xmm0, xmm9
    movsd [rbx + SCR_PTS_Y + rcx * 8], xmm0
    inc ecx
    jmp .xform_pts

    ; Walk each contour & flatten quadratic Beziers into edges
.contours_init:
    mov dword [rbp - 64], 0     ; contour_idx = 0
    mov dword [rbp - 68], 0     ; c_start = 0

.contour_loop:
    mov eax, [rbp - 64]
    cmp eax, [rbp - 56]
    jae .done
    movzx r12d, word [rbx + SCR_ENDPTS + rax * 2]  ; c_end
    mov r13d, [rbp - 68]        ; c_start
    mov [rbp - 72], r12d
    cmp r12d, r13d
    jle .next_contour           ; degenerate 1-point contour

    ; Determine starting on-curve point (start_x, start_y) and iteration [r14d .. r15d]
    movzx eax, byte [rbx + SCR_FLAGS + r13]
    test al, 1
    jnz .c_first_on

    movzx eax, byte [rbx + SCR_FLAGS + r12]
    test al, 1
    jnz .c_last_on

    ; Both first and last off-curve: start = midpoint(last, first), iterate r13..r12
    movsd xmm0, [rbx + SCR_PTS_X + r12 * 8]
    addsd xmm0, [rbx + SCR_PTS_X + r13 * 8]
    mulsd xmm0, [rel ttf_dbl_half]
    movsd xmm1, [rbx + SCR_PTS_Y + r12 * 8]
    addsd xmm1, [rbx + SCR_PTS_Y + r13 * 8]
    mulsd xmm1, [rel ttf_dbl_half]
    mov r14d, r13d              ; iter_i = c_start
    mov r15d, r12d              ; iter_end = c_end (inclusive)
    jmp .c_have_start

.c_first_on:
    movsd xmm0, [rbx + SCR_PTS_X + r13 * 8]
    movsd xmm1, [rbx + SCR_PTS_Y + r13 * 8]
    lea r14d, [r13d + 1]        ; iter_i = c_start + 1
    mov r15d, r12d              ; iter_end = c_end
    jmp .c_have_start

.c_last_on:
    movsd xmm0, [rbx + SCR_PTS_X + r12 * 8]
    movsd xmm1, [rbx + SCR_PTS_Y + r12 * 8]
    mov r14d, r13d              ; iter_i = c_start
    lea r15d, [r12d - 1]        ; iter_end = c_end - 1

.c_have_start:
    movsd [rbp - 88], xmm0      ; start_x
    movsd [rbp - 96], xmm1      ; start_y
    movsd [rbp - 104], xmm0     ; cur_x
    movsd [rbp - 112], xmm1     ; cur_y
    mov dword [rbp - 76], 0     ; has_off = 0

.pt_loop:
    cmp r14d, r15d
    jg .close_contour
    movsd xmm4, [rbx + SCR_PTS_X + r14 * 8]
    movsd xmm5, [rbx + SCR_PTS_Y + r14 * 8]
    movzx eax, byte [rbx + SCR_FLAGS + r14]
    test al, 1
    jz .pt_off

    ; On-curve point (xmm4, xmm5)
    cmp dword [rbp - 76], 0
    je .pt_on_line
    ; Flatten quad (cur, ctrl, pt)
    movsd xmm0, [rbp - 104]
    movsd xmm1, [rbp - 112]
    movsd xmm2, [rbp - 120]
    movsd xmm3, [rbp - 128]
    movsd [rbp - 104], xmm4
    movsd [rbp - 112], xmm5
    mov dword [rbp - 76], 0
    call _ttf_flatten_quad
    jmp .pt_next

.pt_on_line:
    movsd xmm0, [rbp - 104]
    movsd xmm1, [rbp - 112]
    movapd xmm2, xmm4
    movapd xmm3, xmm5
    movsd [rbp - 104], xmm4
    movsd [rbp - 112], xmm5
    call _ttf_emit_edge
    jmp .pt_next

.pt_off:
    ; Off-curve point (xmm4, xmm5)
    cmp dword [rbp - 76], 0
    je .pt_off_store
    ; Consecutive off-curve: implicit midpoint = (ctrl + pt) * 0.5
    movsd xmm2, [rbp - 120]
    movsd xmm3, [rbp - 128]
    movsd xmm6, xmm2
    addsd xmm6, xmm4
    mulsd xmm6, [rel ttf_dbl_half]  ; mid_x
    movsd xmm7, xmm3
    addsd xmm7, xmm5
    mulsd xmm7, [rel ttf_dbl_half]  ; mid_y
    ; Update ctrl = pt, emit quad (cur, old_ctrl, mid), cur = mid
    movsd [rbp - 120], xmm4
    movsd [rbp - 128], xmm5
    movsd xmm0, [rbp - 104]
    movsd xmm1, [rbp - 112]
    movsd [rbp - 104], xmm6
    movsd [rbp - 112], xmm7
    movapd xmm4, xmm6
    movapd xmm5, xmm7
    call _ttf_flatten_quad
    jmp .pt_next

.pt_off_store:
    movsd [rbp - 120], xmm4
    movsd [rbp - 128], xmm5
    mov dword [rbp - 76], 1

.pt_next:
    inc r14d
    jmp .pt_loop

.close_contour:
    movsd xmm4, [rbp - 88]      ; start_x
    movsd xmm5, [rbp - 96]      ; start_y
    cmp dword [rbp - 76], 0
    je .close_line
    movsd xmm0, [rbp - 104]
    movsd xmm1, [rbp - 112]
    movsd xmm2, [rbp - 120]
    movsd xmm3, [rbp - 128]
    call _ttf_flatten_quad
    jmp .next_contour
.close_line:
    movsd xmm0, [rbp - 104]
    movsd xmm1, [rbp - 112]
    movapd xmm2, xmm4
    movapd xmm3, xmm5
    call _ttf_emit_edge

.next_contour:
    mov eax, [rbp - 72]
    inc eax
    mov [rbp - 68], eax         ; c_start = c_end + 1
    inc dword [rbp - 64]
    jmp .contour_loop

    ; ========================================================================
    ; Compound Glyph (numberOfContours < 0)
    ; ========================================================================
.compound_glyph:
    lea r14, [r12 + 10]         ; cursor
.comp_loop:
    lea rax, [r14 + 4]
    cmp rax, r13
    ja .done
    movzx r15d, word [r14]
    rol r15w, 8                 ; comp flags
    movzx ebx, word [r14 + 2]
    rol bx, 8                   ; subGlyphId
    add r14, 4

    ; Parse args (arg1, arg2)
    xor eax, eax                ; dx = 0
    xor ecx, ecx                ; dy = 0
    test r15d, 0x0001           ; ARG_1_AND_2_ARE_WORDS
    jnz .comp_words
    lea rdx, [r14 + 2]
    cmp rdx, r13
    ja .done
    movsx eax, byte [r14]
    movsx ecx, byte [r14 + 1]
    add r14, 2
    jmp .comp_args_done
.comp_words:
    lea rdx, [r14 + 4]
    cmp rdx, r13
    ja .done
    movzx eax, word [r14]
    rol ax, 8
    movsx eax, ax
    movzx ecx, word [r14 + 2]
    rol cx, 8
    movsx ecx, cx
    add r14, 4
.comp_args_done:
    ; Only use dx/dy if ARGS_ARE_XY_VALUES (0x0002) is set
    test r15d, 0x0002
    jnz .comp_xy_ok
    xor eax, eax
    xor ecx, ecx
.comp_xy_ok:
    cvtsi2sd xmm4, eax          ; cdx
    cvtsi2sd xmm5, ecx          ; cdy

    ; Default 2x2 identity: c00=1, c01=0, c10=0, c11=1
    movsd xmm0, [rel ttf_dbl_one]
    xorpd xmm1, xmm1
    xorpd xmm2, xmm2
    movsd xmm3, [rel ttf_dbl_one]

    test r15d, 0x0008           ; WE_HAVE_A_SCALE
    jnz .comp_s1
    test r15d, 0x0040           ; WE_HAVE_AN_X_AND_Y_SCALE
    jnz .comp_s2
    test r15d, 0x0080           ; WE_HAVE_A_TWO_BY_TWO
    jnz .comp_s4
    jmp .comp_compose

.comp_s1:
    lea rdx, [r14 + 2]
    cmp rdx, r13
    ja .done
    movzx eax, word [r14]
    rol ax, 8
    movsx eax, ax
    add r14, 2
    cvtsi2sd xmm0, eax
    mulsd xmm0, [rel ttf_dbl_inv16384]
    movapd xmm3, xmm0
    jmp .comp_compose

.comp_s2:
    lea rdx, [r14 + 4]
    cmp rdx, r13
    ja .done
    movzx eax, word [r14]
    rol ax, 8
    movsx eax, ax
    cvtsi2sd xmm0, eax
    mulsd xmm0, [rel ttf_dbl_inv16384]
    movzx eax, word [r14 + 2]
    rol ax, 8
    movsx eax, ax
    cvtsi2sd xmm3, eax
    mulsd xmm3, [rel ttf_dbl_inv16384]
    add r14, 4
    jmp .comp_compose

.comp_s4:
    lea rdx, [r14 + 8]
    cmp rdx, r13
    ja .done
    movzx eax, word [r14]
    rol ax, 8
    movsx eax, ax
    cvtsi2sd xmm0, eax
    mulsd xmm0, [rel ttf_dbl_inv16384]
    movzx eax, word [r14 + 2]
    rol ax, 8
    movsx eax, ax
    cvtsi2sd xmm2, eax
    mulsd xmm2, [rel ttf_dbl_inv16384]
    movzx eax, word [r14 + 4]
    rol ax, 8
    movsx eax, ax
    cvtsi2sd xmm1, eax
    mulsd xmm1, [rel ttf_dbl_inv16384]
    movzx eax, word [r14 + 6]
    rol ax, 8
    movsx eax, ax
    cvtsi2sd xmm3, eax
    mulsd xmm3, [rel ttf_dbl_inv16384]
    add r14, 8

.comp_compose:
    ; Compose child_xform = parent_xform * comp_xform into [rbp - 176]
    mov r9, [rbp - 48]
    lea r8, [rbp - 176]
    ; n00 = p00*c00 + p01*c10
    movsd xmm6, [r9 + XF_M00]
    mulsd xmm6, xmm0
    movsd xmm7, [r9 + XF_M01]
    mulsd xmm7, xmm2
    addsd xmm6, xmm7
    movsd [r8 + XF_M00], xmm6
    ; n01 = p00*c01 + p01*c11
    movsd xmm6, [r9 + XF_M00]
    mulsd xmm6, xmm1
    movsd xmm7, [r9 + XF_M01]
    mulsd xmm7, xmm3
    addsd xmm6, xmm7
    movsd [r8 + XF_M01], xmm6
    ; n10 = p10*c00 + p11*c10
    movsd xmm6, [r9 + XF_M10]
    mulsd xmm6, xmm0
    movsd xmm7, [r9 + XF_M11]
    mulsd xmm7, xmm2
    addsd xmm6, xmm7
    movsd [r8 + XF_M10], xmm6
    ; n11 = p10*c01 + p11*c11
    movsd xmm6, [r9 + XF_M10]
    mulsd xmm6, xmm1
    movsd xmm7, [r9 + XF_M11]
    mulsd xmm7, xmm3
    addsd xmm6, xmm7
    movsd [r8 + XF_M11], xmm6
    ; ntx = p00*cdx + p01*cdy + ptx
    movsd xmm6, [r9 + XF_M00]
    mulsd xmm6, xmm4
    movsd xmm7, [r9 + XF_M01]
    mulsd xmm7, xmm5
    addsd xmm6, xmm7
    addsd xmm6, [r9 + XF_TX]
    movsd [r8 + XF_TX], xmm6
    ; nty = p10*cdx + p11*cdy + pty
    movsd xmm6, [r9 + XF_M10]
    mulsd xmm6, xmm4
    movsd xmm7, [r9 + XF_M11]
    mulsd xmm7, xmm5
    addsd xmm6, xmm7
    addsd xmm6, [r9 + XF_TY]
    movsd [r8 + XF_TY], xmm6

    ; Recurse into subGlyphId
    mov edi, ebx
    mov rsi, r8
    mov edx, [rbp - 52]
    inc edx
    call _ttf_collect_glyph

    test r15d, 0x0020           ; MORE_COMPONENTS
    jnz .comp_loop

.done:
    add rsp, 152
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_now:
    ret

; ============================================================================
; Internal: _ttf_rasterize_slot(rdi=slot_ptr, esi=glyph_id, edx=px_size)
; Flattens glyph into edges and scanline-rasterizes with 4x vertical
; supersampling + analytic horizontal AA coverage into slot_ptr->TSLOT_BITMAP.
; ============================================================================
_ttf_rasterize_slot:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 120                ; 6 pushes + ret + 120 = 176 (16-byte aligned!)

    ; Locals:
    ; [rbp - 48]  = slot_ptr
    ; [rbp - 52]  = glyph_id
    ; [rbp - 56]  = px_size
    ; [rbp - 60]  = w
    ; [rbp - 64]  = h
    ; [rbp - 68]  = cur_y
    ; [rbp - 72]  = sub_s (0..3)
    ; [rbp - 76]  = isect_cnt
    ; [rbp - 128] = root_xform (48 bytes: rbp-128 .. rbp-81)
    mov [rbp - 48], rdi
    mov [rbp - 52], esi
    mov [rbp - 56], edx

    ; Compute advance width in pixels
    mov edi, esi
    mov esi, edx
    call _ttf_glyph_advance_px
    mov r8, [rbp - 48]
    mov [r8 + TSLOT_ADV], eax
    mov dword [r8 + TSLOT_XOFF], 0
    mov dword [r8 + TSLOT_YOFF], 0
    mov dword [r8 + TSLOT_W], 0
    mov dword [r8 + TSLOT_H], 0

    ; Setup root transform: m00 = scale, m11 = -scale (TrueType Y-UP -> Screen Y-DOWN)
    cvtsi2sd xmm0, dword [rbp - 56]
    cvtsi2sd xmm1, dword [rel g_ttf_units_per_em]
    divsd xmm0, xmm1            ; scale = px_size / unitsPerEm
    xorpd xmm2, xmm2
    movsd xmm3, xmm2
    subsd xmm3, xmm0            ; -scale

    lea r9, [rbp - 128]
    movsd [r9 + XF_M00], xmm0
    movsd [r9 + XF_M01], xmm2
    movsd [r9 + XF_M10], xmm2
    movsd [r9 + XF_M11], xmm3
    movsd [r9 + XF_TX], xmm2
    movsd [r9 + XF_TY], xmm2

    mov dword [rel g_ttf_edge_cnt], 0
    mov dword [rel g_ttf_bbox_valid], 0

    mov edi, [rbp - 52]
    mov rsi, r9
    xor edx, edx
    call _ttf_collect_glyph

    mov r12d, [rel g_ttf_edge_cnt]
    test r12d, r12d
    jz .done

    ; Compute integer bounding box [ix0..ix1) x [iy0..iy1)
    movsd xmm0, [rel g_ttf_min_x]
    call _ttf_floor
    mov r13d, eax               ; ix0
    movsd xmm0, [rel g_ttf_max_x]
    call _ttf_ceil
    mov r14d, eax               ; ix1
    movsd xmm0, [rel g_ttf_min_y]
    call _ttf_floor
    mov r15d, eax               ; iy0
    movsd xmm0, [rel g_ttf_max_y]
    call _ttf_ceil
    mov ebx, eax                ; iy1

    sub r14d, r13d              ; w = ix1 - ix0
    sub ebx, r15d               ; h = iy1 - iy0
    test r14d, r14d
    jle .done
    test ebx, ebx
    jle .done

    ; Clamp w, h to fit in cache slot (max 88x88)
    cmp r14d, 88
    jle .w_ok
    mov r14d, 88
.w_ok:
    cmp ebx, 88
    jle .h_ok
    mov ebx, 88
.h_ok:
    mov [rbp - 60], r14d        ; w
    mov [rbp - 64], ebx         ; h

    mov r8, [rbp - 48]
    mov [r8 + TSLOT_XOFF], r13d
    mov [r8 + TSLOT_YOFF], r15d
    mov [r8 + TSLOT_W], r14d
    mov [r8 + TSLOT_H], ebx

    ; Shift all edges by (-ix0, -iy0) so bitmap sits in [0..w] x [0..h]
    cvtsi2sd xmm6, r13d
    cvtsi2sd xmm7, r15d
    mov rbx, [rel g_ttf_scratch_ptr]
    lea r9, [rbx + SCR_EDGES]
    xor ecx, ecx
.shift_edges:
    cmp ecx, r12d
    jae .scan_init
    movsd xmm0, [r9]
    subsd xmm0, xmm6
    movsd [r9], xmm0
    movsd xmm0, [r9 + 8]
    subsd xmm0, xmm7
    movsd [r9 + 8], xmm0
    movsd xmm0, [r9 + 16]
    subsd xmm0, xmm6
    movsd [r9 + 16], xmm0
    movsd xmm0, [r9 + 24]
    subsd xmm0, xmm7
    movsd [r9 + 24], xmm0
    add r9, 32
    inc ecx
    jmp .shift_edges

    ; ========================================================================
    ; Scanline Rasterization (4x Vertical Supersampling + Analytic Horizontal AA)
    ; ========================================================================
.scan_init:
    mov dword [rbp - 68], 0     ; cur_y = 0

.row_loop:
    mov eax, [rbp - 68]
    cmp eax, [rbp - 64]         ; cur_y < h
    jge .done

    ; Clear coverage row SCR_COV[0..w-1]
    xorpd xmm0, xmm0
    mov ecx, [rbp - 60]
    lea r9, [rbx + SCR_COV]
.clr_cov:
    movsd [r9], xmm0
    add r9, 8
    dec ecx
    jnz .clr_cov

    ; 4 vertical subsamples s = 0..3
    mov dword [rbp - 72], 0
.sub_loop:
    mov eax, [rbp - 72]
    cmp eax, 4
    jge .emit_row

    ; sy = cur_y + ttf_sub_offsets[s]
    cvtsi2sd xmm8, dword [rbp - 68]
    lea rdx, [rel ttf_sub_offsets]
    addsd xmm8, [rdx + rax * 8] ; sy

    ; Collect all active edge intersections with y0 <= sy < y1
    xor r13d, r13d              ; isect_cnt = 0
    xor ecx, ecx                ; e = 0
    lea r9, [rbx + SCR_EDGES]
    lea r10, [rbx + SCR_EDGE_DIR]
.edge_scan:
    cmp ecx, r12d
    jae .sort_isects
    movsd xmm1, [r9 + 8]        ; y0
    ucomisd xmm8, xmm1
    jb .edge_next
    movsd xmm3, [r9 + 24]       ; y1
    ucomisd xmm8, xmm3
    jae .edge_next
    cmp r13d, TTF_MAX_ISECTS
    jae .sort_isects

    ; ix = x0 + (sy - y0) * (x1 - x0) / (y1 - y0)
    movsd xmm0, [r9]            ; x0
    movsd xmm2, [r9 + 16]       ; x1
    subsd xmm2, xmm0            ; dx
    movsd xmm4, xmm8
    subsd xmm4, xmm1            ; sy - y0
    subsd xmm3, xmm1            ; dy (strictly > 0)
    mulsd xmm2, xmm4
    divsd xmm2, xmm3
    addsd xmm0, xmm2            ; ix

    movsd [rbx + SCR_ISECT_X + r13 * 8], xmm0
    movsx eax, byte [r10 + rcx]
    mov [rbx + SCR_ISECT_DIR + r13 * 4], eax
    inc r13d

.edge_next:
    add r9, 32
    inc ecx
    jmp .edge_scan

    ; Insertion sort intersections by x ascending
.sort_isects:
    cmp r13d, 2
    jl .next_sub
    mov ecx, 1
.ins_outer:
    cmp ecx, r13d
    jae .fill_spans
    movsd xmm0, [rbx + SCR_ISECT_X + rcx * 8]
    mov edx, [rbx + SCR_ISECT_DIR + rcx * 4]
    movsxd rax, ecx
    dec rax
.ins_inner:
    test rax, rax
    js .ins_place
    movsd xmm1, [rbx + SCR_ISECT_X + rax * 8]
    ucomisd xmm1, xmm0
    jbe .ins_place
    movsd [rbx + SCR_ISECT_X + rax * 8 + 8], xmm1
    mov r8d, [rbx + SCR_ISECT_DIR + rax * 4]
    mov [rbx + SCR_ISECT_DIR + rax * 4 + 4], r8d
    dec rax
    jmp .ins_inner
.ins_place:
    movsd [rbx + SCR_ISECT_X + rax * 8 + 8], xmm0
    mov [rbx + SCR_ISECT_DIR + rax * 4 + 4], edx
    inc ecx
    jmp .ins_outer

    ; Walk sorted intersections with non-zero winding rule & analytic horizontal AA
.fill_spans:
    xor r14d, r14d              ; winding = 0
    xor ecx, ecx                ; i = 0
    mov r15d, [rbp - 60]        ; w
    cvtsi2sd xmm9, r15d         ; (double)w
    xorpd xmm10, xmm10          ; 0.0
    movsd xmm11, [rel ttf_dbl_quarter] ; 0.25

.span_loop:
    lea eax, [ecx + 1]
    cmp eax, r13d
    jae .next_sub
    add r14d, [rbx + SCR_ISECT_DIR + rcx * 4]
    test r14d, r14d
    jz .span_next

    ; Covered horizontal interval [xa, xb], clamped to [0, w]
    movsd xmm0, [rbx + SCR_ISECT_X + rcx * 8]     ; xa
    movsd xmm1, [rbx + SCR_ISECT_X + rcx * 8 + 8] ; xb
    maxsd xmm0, xmm10
    minsd xmm0, xmm9
    maxsd xmm1, xmm10
    minsd xmm1, xmm9
    ucomisd xmm1, xmm0
    jbe .span_next

    ; pxa = (int)xa, pxb = (int)xb
    cvttsd2si r8d, xmm0         ; pxa
    cvttsd2si r9d, xmm1         ; pxb
    cmp r8d, r15d
    jge .span_next
    cmp r8d, r9d
    jne .span_multi

    ; Entire interval inside single pixel pxa
    movsd xmm2, xmm1
    subsd xmm2, xmm0
    mulsd xmm2, xmm11
    addsd xmm2, [rbx + SCR_COV + r8 * 8]
    movsd [rbx + SCR_COV + r8 * 8], xmm2
    jmp .span_next

.span_multi:
    ; Left partial pixel pxa: cov += (pxa + 1 - xa) * 0.25
    lea eax, [r8d + 1]
    cvtsi2sd xmm2, eax
    subsd xmm2, xmm0
    mulsd xmm2, xmm11
    addsd xmm2, [rbx + SCR_COV + r8 * 8]
    movsd [rbx + SCR_COV + r8 * 8], xmm2

    ; Full interior pixels (pxa + 1 .. min(pxb, w) - 1)
    mov r10d, r9d
    cmp r10d, r15d
    jle .mid_loop
    mov r10d, r15d
.mid_loop:
    cmp eax, r10d
    jge .right_partial
    movsd xmm2, [rbx + SCR_COV + rax * 8]
    addsd xmm2, xmm11
    movsd [rbx + SCR_COV + rax * 8], xmm2
    inc eax
    jmp .mid_loop

.right_partial:
    cmp r9d, r15d
    jge .span_next
    cvtsi2sd xmm2, r9d
    movsd xmm3, xmm1
    subsd xmm3, xmm2            ; xb - pxb
    mulsd xmm3, xmm11
    addsd xmm3, [rbx + SCR_COV + r9 * 8]
    movsd [rbx + SCR_COV + r9 * 8], xmm3

.span_next:
    inc ecx
    jmp .span_loop

.next_sub:
    inc dword [rbp - 72]
    jmp .sub_loop

    ; Convert coverage row SCR_COV[0..w-1] -> u8 alpha[0..255] in slot bitmap
.emit_row:
    mov eax, [rbp - 68]
    imul eax, [rbp - 60]        ; row_off = cur_y * w
    mov r8, [rbp - 48]
    lea r8, [r8 + TSLOT_BITMAP + rax]
    xor ecx, ecx
    mov edx, [rbp - 60]
    movsd xmm5, [rel ttf_dbl_255]
    movsd xmm6, [rel ttf_dbl_half]
.conv_px:
    cmp ecx, edx
    jae .next_row
    movsd xmm0, [rbx + SCR_COV + rcx * 8]
    mulsd xmm0, xmm5
    addsd xmm0, xmm6
    cvttsd2si eax, xmm0
    test eax, eax
    jns .c_hi
    xor eax, eax
.c_hi:
    cmp eax, 255
    jle .c_st
    mov eax, 255
.c_st:
    mov [r8 + rcx], al
    inc ecx
    jmp .conv_px

.next_row:
    inc dword [rbp - 68]
    jmp .row_loop

.done:
    add rsp, 120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: _ttf_get_glyph_slot(edi=codepoint, esi=px_size) -> rax=slot_ptr
; Looks up (cp, px_size) in 512-slot hash cache; rasterizes on miss.
; ============================================================================
_ttf_get_glyph_slot:
    push rbx
    push r12
    push r13

    mov r12d, edi               ; cp
    mov edi, esi
    call _ttf_clamp_px
    mov r13d, eax               ; clamped px_size

    ; Hash: ((cp * 2654435761) ^ (px_size * 40503)) & 511
    imul eax, r12d, 2654435761
    imul ecx, r13d, 40503
    xor eax, ecx
    and eax, TTF_CACHE_SLOTS - 1

    shl rax, 13                 ; * 8192 (TTF_SLOT_SIZE)
    add rax, [rel g_ttf_cache_ptr]
    mov rbx, rax                ; slot_ptr

    cmp [rbx + TSLOT_CP], r12d
    jne .miss
    cmp [rbx + TSLOT_PX], r13d
    jne .miss

    inc qword [rel g_ttf_cache_hits]
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret

.miss:
    inc qword [rel g_ttf_cache_misses]
    mov edi, r12d
    call _ttf_find_glyph
    mov esi, eax                ; glyph_id
    mov rdi, rbx                ; slot_ptr
    mov edx, r13d               ; px_size
    call _ttf_rasterize_slot

    mov [rbx + TSLOT_CP], r12d
    mov [rbx + TSLOT_PX], r13d
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ttf_measure_char(edi=codepoint, esi=px_size) -> eax (advance width in px)
; ============================================================================
ttf_measure_char:
    cmp dword [rel g_ttf_active], 0
    je .inactive
    push rbx
    mov ebx, edi
    mov edi, esi
    call _ttf_clamp_px
    mov esi, eax
    mov edi, ebx
    call _ttf_get_glyph_slot
    mov eax, [rax + TSLOT_ADV]
    pop rbx
    ret
.inactive:
    mov eax, 8
    ret

; ============================================================================
; ttf_measure_text(rdi=str, esi=len, edx=px_size) -> eax (total width in px)
; Handles internal Latin-1 DOM bytes (0x80->U+20AC, 0x95->U+2022,
; 0x96->U+2013, 0x97->U+2014, 0xA0..0xFF->U+00A0..U+00FF).
; ============================================================================
ttf_measure_text:
    xor eax, eax
    test rdi, rdi
    jz .ret_now
    test esi, esi
    jle .ret_now
    cmp dword [rel g_ttf_active], 0
    je .ret_now

    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi                ; str
    mov r13d, esi               ; len
    mov edi, edx
    call _ttf_clamp_px
    mov r14d, eax               ; px_size
    xor ebx, ebx                ; total_w = 0

.loop:
    movzx edi, byte [r12]
    call _ttf_map_byte
    mov edi, eax
    mov esi, r14d
    call _ttf_get_glyph_slot
    add ebx, [rax + TSLOT_ADV]
    inc r12
    dec r13d
    jnz .loop

    mov eax, ebx
    pop r14
    pop r13
    pop r12
    pop rbx
.ret_now:
    ret

; ============================================================================
; ttf_draw_char(rdi=fb, esi=x, edx=y, ecx=codepoint, r8d=px_size, r9d=color) -> eax (adv)
; Alpha-blends cached 8-bit AA glyph bitmap into fb at baseline (y + ascent_px).
; ============================================================================
ttf_draw_char:
    cmp dword [rel g_ttf_active], 0
    je .ret_zero
    cmp qword [rdi + FB_PIXELS], 0
    je .ret_zero

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; 6 pushes + ret + 40 = 96 (16-byte aligned!)

    mov [rbp - 48], rdi         ; fb_ptr
    mov [rbp - 52], esi         ; draw_x
    mov [rbp - 56], edx         ; draw_y
    mov [rbp - 60], r9d         ; color

    mov edi, r8d
    call _ttf_clamp_px
    mov r12d, eax               ; px_size

    ; Fetch (or rasterize) glyph slot
    mov edi, ecx                ; codepoint
    mov esi, r12d               ; px_size
    call _ttf_get_glyph_slot
    mov rbx, rax                ; slot_ptr

    mov eax, [rbx + TSLOT_ADV]
    mov [rbp - 64], eax         ; saved adv_px

    mov r13d, [rbx + TSLOT_W]
    mov r14d, [rbx + TSLOT_H]
    test r13d, r13d
    jle .done
    test r14d, r14d
    jle .done

    ; ascent_px = (ascent * px_size) / unitsPerEm
    mov eax, [rel g_ttf_ascent]
    imul eax, r12d
    cdq
    idiv dword [rel g_ttf_units_per_em]
    ; dst_y0 = draw_y + ascent_px + yoff
    add eax, [rbp - 56]
    add eax, [rbx + TSLOT_YOFF]
    mov [rbp - 68], eax         ; dst_y0

    ; dst_x0 = draw_x + xoff
    mov eax, [rbp - 52]
    add eax, [rbx + TSLOT_XOFF]
    mov [rbp - 72], eax         ; dst_x0

    mov r12, [rbp - 48]         ; fb_ptr
    ; Quick visibility reject
    mov ecx, [rbp - 72]
    cmp ecx, [r12 + FB_WIDTH]
    jge .done
    add ecx, r13d
    test ecx, ecx
    jle .done
    mov ecx, [rbp - 68]
    cmp ecx, [r12 + FB_HEIGHT]
    jge .done
    add ecx, r14d
    test ecx, ecx
    jle .done

    ; Preload SSE2 8-bit alpha-blend constants
    mov ebp, [rbp - 60]
    or ebp, 0xFF000000          ; opaque fg color
    pxor xmm6, xmm6
    movd xmm5, ebp
    punpcklbw xmm5, xmm6        ; [fgB, fgG, fgR, fgA]
    mov eax, 127
    movd xmm7, eax
    pshuflw xmm7, xmm7, 0       ; [127, 127, 127, 127]
    mov eax, 255
    movd xmm8, eax
    pshuflw xmm8, xmm8, 0       ; [255, 255, 255, 255]
    mov eax, 1
    movd xmm9, eax
    pshuflw xmm9, xmm9, 0       ; [1, 1, 1, 1]

    lea r15, [rbx + TSLOT_BITMAP] ; src_row
    mov r8, [r12 + FB_PIXELS]
    movsxd r9, dword [r12 + FB_STRIDE]
    mov r10d, [r12 + FB_WIDTH]
    mov r11d, [r12 + FB_HEIGHT]

    xor ecx, ecx                ; by = 0..h-1
.by_loop:
    cmp ecx, r14d
    jge .done
    mov edx, [rsp + 12]         ; dst_y0 (rbp-68 == rsp+12 since sub rsp,40 after 5 pushes: rbp-40-40=rbp-80, rbp-68=rsp+12)
    add edx, ecx                ; py = dst_y0 + by
    test edx, edx
    js .by_next
    cmp edx, r11d
    jge .done

    movsxd rax, edx
    imul rax, r9
    add rax, r8                 ; dst_row = fb_pixels + py * stride

    xor esi, esi                ; bx = 0..w-1
.bx_loop:
    cmp esi, r13d
    jge .by_next
    movzx edi, byte [r15 + rsi] ; alpha (0..255)
    test edi, edi
    jz .bx_next

    mov edx, [rsp + 8]          ; dst_x0 (rbp-72 == rsp+8)
    add edx, esi                ; px = dst_x0 + bx
    test edx, edx
    js .bx_next
    cmp edx, r10d
    jge .by_next

    cmp edi, 255
    je .px_opaque

    ; Exact 8-bit alpha blend: (fg*a + bg*(255-a) + 127) / 255
    ; Exact /255 for v in [0..65152]: (v + 1 + (v >> 8)) >> 8
    movd xmm0, [rax + rdx * 4]
    punpcklbw xmm0, xmm6        ; bg
    movd xmm1, edi
    pshuflw xmm1, xmm1, 0       ; a
    movdqa xmm2, xmm8
    psubw xmm2, xmm1            ; 255 - a
    pmullw xmm0, xmm2           ; bg * (255 - a)
    pmullw xmm1, xmm5           ; fg * a
    paddw xmm0, xmm1
    paddw xmm0, xmm7            ; + 127
    movdqa xmm3, xmm0
    psrlw xmm3, 8
    paddw xmm0, xmm3
    paddw xmm0, xmm9            ; + 1
    psrlw xmm0, 8
    packuswb xmm0, xmm6
    movd edi, xmm0
    or edi, 0xFF000000
    mov [rax + rdx * 4], edi
    jmp .bx_next

.px_opaque:
    mov [rax + rdx * 4], ebp

.bx_next:
    inc esi
    jmp .bx_loop

.by_next:
    add r15, r13
    inc ecx
    jmp .by_loop

.done:
    mov eax, [rsp + 16]         ; adv_px (rbp-64 == rsp+16)
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.ret_zero:
    xor eax, eax
    ret
