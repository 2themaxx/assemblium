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
%define TTF_MAX_FONTS       3

; TtfFont descriptor (128 bytes each, for primary + up to 2 fallback fonts)
%define TF_ACTIVE           0       ; dword
%define TF_UNITS_PER_EM     4       ; dword
%define TF_LOCA_FMT         8       ; dword
%define TF_NUM_GLYPHS       12      ; dword
%define TF_ASCENT           16      ; dword
%define TF_DESCENT          20      ; dword
%define TF_NUM_HMETRICS     24      ; dword
%define TF_CMAP4_SEGS       28      ; dword
%define TF_CMAP12_GROUPS    32      ; dword
%define TF_PAD              36      ; dword
%define TF_DATA             40      ; qword
%define TF_SIZE_BYTES       48      ; qword
%define TF_CMAP4_PTR        56      ; qword
%define TF_CMAP12_PTR       64      ; qword
%define TF_HMTX_PTR         72      ; qword
%define TF_HMTX_LEN         80      ; qword
%define TF_LOCA_PTR         88      ; qword
%define TF_LOCA_LEN         96      ; qword
%define TF_GLYF_PTR         104     ; qword
%define TF_GLYF_LEN         112     ; qword
%define TF_STRUCT_SIZE      128

; Cache slot header layout (32 bytes)
%define TSLOT_CP            0       ; dword (-1 = empty)
%define TSLOT_PX            4       ; dword
%define TSLOT_ADV           8       ; dword
%define TSLOT_XOFF          12      ; dword (signed)
%define TSLOT_YOFF          16      ; dword (signed)
%define TSLOT_W             20      ; dword
%define TSLOT_H             24      ; dword
%define TSLOT_ASCENT        28      ; dword (ascent_px from rasterizing font)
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
ttf_fallback1_path: db "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf", 0
ttf_fallback2_path: db "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf", 0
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
g_ttf_cmap12_groups: resd 1
g_ttf_font_cnt:     resd 1

g_ttf_data:         resq 1
g_ttf_size:         resq 1
g_ttf_cmap4_ptr:    resq 1
g_ttf_cmap12_ptr:   resq 1
g_ttf_hmtx_ptr:     resq 1
g_ttf_hmtx_len:     resq 1
g_ttf_loca_ptr:     resq 1
g_ttf_loca_len:     resq 1
g_ttf_glyf_ptr:     resq 1
g_ttf_glyf_len:     resq 1
g_ttf_cache_ptr:    resq 1
g_ttf_scratch_ptr:  resq 1

align 8
g_ttf_fonts:        resb (TTF_MAX_FONTS * TF_STRUCT_SIZE)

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
global utf8_decode_next
global g_ttf_cache_hits, g_ttf_cache_misses

; ============================================================================
; utf8_decode_next(rdi=ptr, rsi=rem_len) -> eax=unicode_codepoint, edx=bytes_consumed
; Decodes 1/2/3/4-byte UTF-8 sequences cleanly; gracefully falls back to
; ISO-8859-1 / CP1252 single-byte mapping for legacy non-UTF-8 pages/strings.
; ============================================================================
utf8_decode_next:
    test rsi, rsi
    jle .empty
    movzx eax, byte [rdi]
    cmp eax, 0x80
    jb .ascii

    ; 2-byte UTF-8: 110xxxxx 10xxxxxx (lead byte 0xC2..0xDF)
    cmp eax, 0xC2
    jb .legacy_byte
    cmp eax, 0xDF
    ja .chk3
    cmp rsi, 2
    jb .legacy_byte
    movzx ecx, byte [rdi + 1]
    mov edx, ecx
    and edx, 0xC0
    cmp edx, 0x80
    jne .legacy_byte
    and eax, 0x1F
    shl eax, 6
    and ecx, 0x3F
    or eax, ecx
    mov edx, 2
    ret

.chk3:
    ; 3-byte UTF-8: 1110xxxx 10xxxxxx 10xxxxxx (lead byte 0xE0..0xEF)
    cmp eax, 0xEF
    ja .chk4
    cmp rsi, 3
    jb .legacy_byte
    movzx ecx, byte [rdi + 1]
    mov edx, ecx
    and edx, 0xC0
    cmp edx, 0x80
    jne .legacy_byte
    movzx r8d, byte [rdi + 2]
    mov edx, r8d
    and edx, 0xC0
    cmp edx, 0x80
    jne .legacy_byte
    and eax, 0x0F
    shl eax, 12
    and ecx, 0x3F
    shl ecx, 6
    and r8d, 0x3F
    or eax, ecx
    or eax, r8d
    ; Reject overlong (< 0x800) or UTF-16 surrogates (0xD800..0xDFFF)
    cmp eax, 0x800
    jb .legacy_byte
    cmp eax, 0xD800
    jb .ok3
    cmp eax, 0xDFFF
    jbe .legacy_byte
.ok3:
    mov edx, 3
    ret

.chk4:
    ; 4-byte UTF-8: 11110xxx 10xxxxxx 10xxxxxx 10xxxxxx (lead byte 0xF0..0xF4)
    cmp eax, 0xF4
    ja .legacy_byte
    cmp rsi, 4
    jb .legacy_byte
    movzx ecx, byte [rdi + 1]
    mov edx, ecx
    and edx, 0xC0
    cmp edx, 0x80
    jne .legacy_byte
    movzx r8d, byte [rdi + 2]
    mov edx, r8d
    and edx, 0xC0
    cmp edx, 0x80
    jne .legacy_byte
    movzx r9d, byte [rdi + 3]
    mov edx, r9d
    and edx, 0xC0
    cmp edx, 0x80
    jne .legacy_byte
    and eax, 0x07
    shl eax, 18
    and ecx, 0x3F
    shl ecx, 12
    and r8d, 0x3F
    shl r8d, 6
    and r9d, 0x3F
    or eax, ecx
    or eax, r8d
    or eax, r9d
    cmp eax, 0x10000
    jb .legacy_byte
    cmp eax, 0x10FFFF
    ja .legacy_byte
    mov edx, 4
    ret

.ascii:
    cmp eax, 0x20
    jae .ascii_ok
    mov eax, 0x20
.ascii_ok:
    mov edx, 1
    ret

.legacy_byte:
    movzx edi, byte [rdi]
    call _ttf_map_byte
    mov edx, 1
    ret

.empty:
    mov eax, 0x20
    xor edx, edx
    ret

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
; Internal: _ttf_bind_font(rdi=font_ptr)
; Binds a TtfFont slot to the active rasterizer global table pointers.
; ============================================================================
_ttf_bind_font:
    mov eax, [rdi + TF_UNITS_PER_EM]
    mov [rel g_ttf_units_per_em], eax
    mov eax, [rdi + TF_LOCA_FMT]
    mov [rel g_ttf_loca_fmt], eax
    mov eax, [rdi + TF_NUM_GLYPHS]
    mov [rel g_ttf_num_glyphs], eax
    mov eax, [rdi + TF_ASCENT]
    mov [rel g_ttf_ascent], eax
    mov eax, [rdi + TF_DESCENT]
    mov [rel g_ttf_descent], eax
    mov eax, [rdi + TF_NUM_HMETRICS]
    mov [rel g_ttf_num_hmetrics], eax
    mov eax, [rdi + TF_CMAP4_SEGS]
    mov [rel g_ttf_cmap4_segs], eax
    mov eax, [rdi + TF_CMAP12_GROUPS]
    mov [rel g_ttf_cmap12_groups], eax
    mov rax, [rdi + TF_DATA]
    mov [rel g_ttf_data], rax
    mov rax, [rdi + TF_SIZE_BYTES]
    mov [rel g_ttf_size], rax
    mov rax, [rdi + TF_CMAP4_PTR]
    mov [rel g_ttf_cmap4_ptr], rax
    mov rax, [rdi + TF_CMAP12_PTR]
    mov [rel g_ttf_cmap12_ptr], rax
    mov rax, [rdi + TF_HMTX_PTR]
    mov [rel g_ttf_hmtx_ptr], rax
    mov rax, [rdi + TF_HMTX_LEN]
    mov [rel g_ttf_hmtx_len], rax
    mov rax, [rdi + TF_LOCA_PTR]
    mov [rel g_ttf_loca_ptr], rax
    mov rax, [rdi + TF_LOCA_LEN]
    mov [rel g_ttf_loca_len], rax
    mov rax, [rdi + TF_GLYF_PTR]
    mov [rel g_ttf_glyf_ptr], rax
    mov rax, [rdi + TF_GLYF_LEN]
    mov [rel g_ttf_glyf_len], rax
    ret

; ============================================================================
; Internal: _ttf_parse_sfnt_into(rdi=sfnt_ptr, rsi=sfnt_len, rdx=font_ptr) -> rax=1/0
; Parses head/maxp/cmap(format 4 + format 12)/hhea/hmtx/loca/glyf into font_ptr.
; ============================================================================
_ttf_parse_sfnt_into:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 152                ; 6 pushes + ret + 152 = 208 (16-byte aligned!)

    ; Locals on stack:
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
    ; [rsp + 112] = font_ptr (qword)
    ; [rsp + 120] = cmap12_ptr (qword)
    ; [rsp + 128] = cmap12_groups (d) / cmap4_segs (d)

    mov rbx, rdi                ; font_base
    mov r13, rsi                ; font_size
    mov [rsp + 112], rdx        ; font_ptr
    test rbx, rbx
    jz .fail
    test rdx, rdx
    jz .fail
    cmp r13, 64
    jb .fail
    cmp r13, (32 * 1024 * 1024)
    ja .fail

    ; Validate SFNT offset table: numTables at +4 (BE)
    movzx r14d, word [rbx + 4]
    rol r14w, 8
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
    mov [rsp + 120], rax
    mov [rsp + 128], rax

    ; Scan SFNT table directory
    xor ecx, ecx
.dir_loop:
    cmp ecx, r14d
    jae .dir_done
    mov eax, ecx
    shl eax, 4
    lea r8, [rbx + rax + 12]
    mov r9d, [r8]
    mov r10d, [r8 + 8]
    bswap r10d
    mov r11d, [r8 + 12]
    bswap r11d

    lea rax, [r10 + r11]
    cmp rax, r13
    ja .dir_next
    lea rdx, [rbx + r10]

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

    ; Parse head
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

    ; Parse maxp
    mov r8, [rsp + 8]
    movzx eax, word [r8 + 4]
    rol ax, 8
    test eax, eax
    jz .fail
    mov [rsp + 96], eax

    ; Parse hhea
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
    ; Validate hmtx table has at least numOfLongHorMetrics * 4 bytes (or clamp)
    mov rcx, [rsp + 48]         ; hmtx_len
    shr rcx, 2                  ; max valid hMetrics entries
    test rcx, rcx
    jz .fail
    cmp rax, rcx
    jbe .hm_ok
    mov eax, ecx
.hm_ok:
    mov [rsp + 100], eax

    ; Parse cmap: locate BOTH format 4 (BMP) AND format 12 (full Unicode) subtables!
    mov r8, [rsp + 16]          ; cmap_ptr
    mov r9, [rsp + 32]          ; cmap_len
    movzx r10d, word [r8 + 2]
    rol r10w, 8                 ; numSubtables
    xor ecx, ecx
    xor r15, r15                ; best format 4 subtable ptr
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
    je .cmap_f4
    cmp r12d, 12
    je .cmap_f12
    jmp .cmap_next

.cmap_f4:
    cmp eax, 3
    jne .cmap4_chk0
    cmp esi, 1
    jne .cmap_next
    mov r15, r11                ; preferred (3, 1)
    jmp .cmap_next
.cmap4_chk0:
    test eax, eax
    jnz .cmap_next
    test r15, r15
    jnz .cmap_next
    mov r15, r11
    jmp .cmap_next

.cmap_f12:
    ; Validate format 12: u32 numGroups at +12, 12 bytes per group starting at +16
    mov edx, [r11 + 12]
    bswap edx                   ; numGroups
    test edx, edx
    jz .cmap_next
    cmp edx, 131072
    ja .cmap_next
    imul r12, rdx, 12
    add r12, 16
    add r12, rdi
    cmp r12, r9
    ja .cmap_next
    ; Prefer platform 3 enc 10 or platform 0 enc 4, else first valid format 12
    cmp eax, 3
    jne .cmap12_chk0
    cmp esi, 10
    jne .cmap12_fb
    mov [rsp + 120], r11
    mov [rsp + 128], edx
    jmp .cmap_next
.cmap12_chk0:
    test eax, eax
    jnz .cmap_next
    cmp esi, 4
    jne .cmap12_fb
    cmp qword [rsp + 120], 0
    jne .cmap_next
    mov [rsp + 120], r11
    mov [rsp + 128], edx
    jmp .cmap_next
.cmap12_fb:
    cmp qword [rsp + 120], 0
    jne .cmap_next
    mov [rsp + 120], r11
    mov [rsp + 128], edx
.cmap_next:
    inc ecx
    jmp .cmap_loop

.cmap_done:
    xor r12d, r12d              ; cmap4_segs = 0
    test r15, r15
    jz .chk_any_cmap
    movzx r12d, word [r15 + 6]
    rol r12w, 8
    test r12d, 1
    jnz .bad_cmap4              ; segCountX2 must be even
    shr r12d, 1                 ; segCount
    test r12d, r12d
    jz .bad_cmap4
    ; Verify entire format 4 header + 4*segCount arrays fit inside cmap table
    mov rax, r15
    sub rax, [rsp + 16]         ; subtable offset inside cmap
    mov rcx, r12
    shl rcx, 3                  ; 8 * segCount
    add rax, rcx
    add rax, 16                 ; 14-byte header + 2-byte reservedPad
    cmp rax, [rsp + 32]         ; <= cmap_len?
    jbe .chk_any_cmap
.bad_cmap4:
    xor r12d, r12d
    xor r15, r15                ; invalid format 4
.chk_any_cmap:
    mov [rsp + 132], r12d
    mov rax, r15
    or rax, [rsp + 120]
    jz .fail                    ; need at least format 4 or format 12

    ; Commit parsed fields into font_ptr
    mov rdx, [rsp + 112]
    mov [rdx + TF_DATA], rbx
    mov [rdx + TF_SIZE_BYTES], r13
    mov [rdx + TF_CMAP4_PTR], r15
    mov eax, [rsp + 132]
    mov [rdx + TF_CMAP4_SEGS], eax
    mov rax, [rsp + 120]
    mov [rdx + TF_CMAP12_PTR], rax
    mov eax, [rsp + 128]
    mov [rdx + TF_CMAP12_GROUPS], eax
    mov rax, [rsp + 40]
    mov [rdx + TF_HMTX_PTR], rax
    mov rax, [rsp + 48]
    mov [rdx + TF_HMTX_LEN], rax
    mov rax, [rsp + 56]
    mov [rdx + TF_LOCA_PTR], rax
    mov rax, [rsp + 64]
    mov [rdx + TF_LOCA_LEN], rax
    mov rax, [rsp + 72]
    mov [rdx + TF_GLYF_PTR], rax
    mov rax, [rsp + 80]
    mov [rdx + TF_GLYF_LEN], rax
    mov eax, [rsp + 88]
    mov [rdx + TF_UNITS_PER_EM], eax
    mov eax, [rsp + 92]
    mov [rdx + TF_LOCA_FMT], eax
    mov eax, [rsp + 96]
    mov [rdx + TF_NUM_GLYPHS], eax
    mov eax, [rsp + 100]
    mov [rdx + TF_NUM_HMETRICS], eax
    mov eax, [rsp + 104]
    mov [rdx + TF_ASCENT], eax
    mov eax, [rsp + 108]
    mov [rdx + TF_DESCENT], eax
    mov dword [rdx + TF_ACTIVE], 1

    mov eax, 1
    jmp .epilogue
.fail:
    xor eax, eax
.epilogue:
    add rsp, 152
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: _ttf_ensure_buffers() -> rax=1 ok, 0 fail
; Ensures 512-slot glyph cache & 384KB scratch buffer are allocated, clears cache.
; ============================================================================
_ttf_ensure_buffers:
    mov rax, [rel g_ttf_cache_ptr]
    test rax, rax
    jnz .clear_cache
    mov rdi, TTF_CACHE_SLOTS * TTF_SLOT_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_ttf_cache_ptr], rax
.clear_cache:
    mov rdx, rax
    mov ecx, TTF_CACHE_SLOTS
.init_cache:
    mov dword [rdx + TSLOT_CP], -1
    add rdx, TTF_SLOT_SIZE
    dec ecx
    jnz .init_cache

    cmp qword [rel g_ttf_scratch_ptr], 0
    jne .ok
    mov rdi, TTF_SCRATCH_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_ttf_scratch_ptr], rax
.ok:
    mov qword [rel g_ttf_cache_hits], 0
    mov qword [rel g_ttf_cache_misses], 0
    mov eax, 1
    ret
.fail:
    xor eax, eax
    ret

; ============================================================================
; ttf_load_memory(rdi=sfnt_ptr, rsi=sfnt_len) -> rax=1 if loaded, 0 on error
; Parses an in-memory SFNT (.ttf) buffer into primary slot 0 (preserving any
; loaded fallback fonts in slots 1..2) and clears the 512-slot glyph cache.
; ============================================================================
ttf_load_memory:
    push rbx
    lea rbx, [rel g_ttf_fonts]
    mov rdx, rbx
    call _ttf_parse_sfnt_into
    test eax, eax
    jz .fail
    call _ttf_ensure_buffers
    test eax, eax
    jz .fail
    mov rdi, rbx
    call _ttf_bind_font
    cmp dword [rel g_ttf_font_cnt], 1
    jae .cnt_ok
    mov dword [rel g_ttf_font_cnt], 1
.cnt_ok:
    mov dword [rel g_ttf_active], 1
    mov eax, 1
    pop rbx
    ret
.fail:
    xor eax, eax
    pop rbx
    ret

; ============================================================================
; Internal: _ttf_load_file_into(rdi=path_cstr, rsi=font_ptr) -> rax=1 ok, 0 fail
; ============================================================================
_ttf_load_file_into:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 152                ; stat buf (144) + align

    mov rbx, rsi                ; font_ptr
    mov rsi, rdi                ; path
    mov edi, AT_FDCWD
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .fail
    mov r12d, eax               ; fd

    mov edi, r12d
    mov rsi, rsp
    call sys_fstat
    test rax, rax
    js .fail_close

    mov r13, [rsp + STAT_ST_SIZE]
    cmp r13, 64
    jb .fail_close
    cmp r13, (32 * 1024 * 1024)
    ja .fail_close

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
    mov rdx, rbx
    call _ttf_parse_sfnt_into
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
; ttf_init(rdi=path_cstr_or_null) -> rax=1 if loaded, 0 if unavailable
; Loads primary TrueType font + up to 2 system fallback fonts (LiberationSans,
; DejaVuSerif) into g_ttf_fonts[0..2].
; ============================================================================
ttf_init:
    push rbx
    push r12
    cmp dword [rel g_ttf_active], 0
    jne .ret_one

    mov r12, rdi                ; optional custom primary path
    lea rbx, [rel g_ttf_fonts]
    mov dword [rel g_ttf_font_cnt], 0

    ; Slot 0: Primary (user path if specified, else DejaVuSans.ttf)
    mov rdi, r12
    test rdi, rdi
    jnz .have_p0
    lea rdi, [rel ttf_default_path]
.have_p0:
    mov rsi, rbx
    call _ttf_load_file_into
    test eax, eax
    jnz .p0_ok
    ; If user explicitly passed --font <path> and it failed, fall back to embedded bitmap AA!
    test r12, r12
    jnz .fail
    jmp .try_fb1_as_primary
.p0_ok:
    mov dword [rel g_ttf_font_cnt], 1
    jmp .load_fb1

.try_fb1_as_primary:
    ; If primary missing, try fallback1 as slot 0
    lea rdi, [rel ttf_fallback1_path]
    mov rsi, rbx
    call _ttf_load_file_into
    test eax, eax
    jz .fail
    mov dword [rel g_ttf_font_cnt], 1
    jmp .load_fb2

.load_fb1:
    ; Slot 1: LiberationSans-Regular.ttf
    mov eax, [rel g_ttf_font_cnt]
    imul rcx, rax, TF_STRUCT_SIZE
    lea rsi, [rbx + rcx]
    lea rdi, [rel ttf_fallback1_path]
    call _ttf_load_file_into
    test eax, eax
    jz .load_fb2
    inc dword [rel g_ttf_font_cnt]

.load_fb2:
    ; Slot 2: DejaVuSerif.ttf
    mov eax, [rel g_ttf_font_cnt]
    cmp eax, TTF_MAX_FONTS
    jae .finalize
    imul rcx, rax, TF_STRUCT_SIZE
    lea rsi, [rbx + rcx]
    lea rdi, [rel ttf_fallback2_path]
    call _ttf_load_file_into
    test eax, eax
    jz .finalize
    inc dword [rel g_ttf_font_cnt]

.finalize:
    call _ttf_ensure_buffers
    test eax, eax
    jz .fail
    mov rdi, rbx
    call _ttf_bind_font
    mov dword [rel g_ttf_active], 1

.ret_one:
    mov eax, 1
    pop r12
    pop rbx
    ret
.fail:
    xor eax, eax
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _ttf_find_glyph_in_font(rdi=font_ptr, esi=codepoint) -> eax=glyph_id
; Supports BOTH cmap format 12 (full Unicode U+0000..U+10FFFF, O(log N) binary
; search) AND cmap format 4 (BMP U+0000..U+FFFF). Returns 0 if missing.
; ============================================================================
_ttf_find_glyph_in_font:
    ; Try cmap format 12 first if available (covers full Unicode including BMP!)
    mov r8, [rdi + TF_CMAP12_PTR]
    test r8, r8
    jz .try_fmt4
    mov r9d, [rdi + TF_CMAP12_GROUPS]
    test r9d, r9d
    jz .try_fmt4

    ; Binary search groups[0..r9d-1] at r8 + 16 (each group = 12 bytes)
    lea r11, [r8 + 16]
    xor ecx, ecx                ; lo = 0
    lea edx, [r9d - 1]          ; hi = numGroups - 1
.f12_bs:
    cmp ecx, edx
    jg .f12_miss
    mov eax, ecx
    add eax, edx
    shr eax, 1                  ; mid
    imul r10, rax, 12
    mov r8d, [r11 + r10]
    bswap r8d                   ; startCharCode
    cmp esi, r8d
    jb .f12_go_left
    mov r9d, [r11 + r10 + 4]
    bswap r9d                   ; endCharCode
    cmp esi, r9d
    ja .f12_go_right
    ; Found group! glyph = startGlyphID + (cp - startCharCode)
    mov eax, [r11 + r10 + 8]
    bswap eax                   ; startGlyphID
    sub esi, r8d
    add eax, esi
    cmp eax, [rdi + TF_NUM_GLYPHS]
    jae .notdef
    ret
.f12_go_left:
    lea edx, [eax - 1]
    jmp .f12_bs
.f12_go_right:
    lea ecx, [eax + 1]
    jmp .f12_bs
.f12_miss:
    ; Fall through to format 4 in case cmap12 was sparse

.try_fmt4:
    cmp esi, 0xFFFF
    ja .notdef
    mov r8, [rdi + TF_CMAP4_PTR]
    test r8, r8
    jz .notdef
    mov r9d, [rdi + TF_CMAP4_SEGS]
    mov r10d, r9d
    shl r10d, 1                 ; segCountX2

    lea r11, [r8 + 14]          ; endCode[]
    xor ecx, ecx                ; i = 0
.seg_loop:
    cmp ecx, r9d
    jae .notdef
    movzx eax, word [r11 + rcx * 2]
    rol ax, 8                   ; endCode[i]
    cmp esi, eax
    jbe .found_seg
    inc ecx
    jmp .seg_loop

.found_seg:
    lea rdx, [r11 + r10 + 2]
    movzx eax, word [rdx + rcx * 2]
    rol ax, 8                   ; startCode[i]
    cmp esi, eax
    jb .notdef
    mov r9d, eax                ; save startCode[i]

    lea rdx, [rdx + r10]
    movzx r8d, word [rdx + rcx * 2]
    rol r8w, 8                  ; idDelta[i]

    lea rdx, [rdx + r10]
    lea r11, [rdx + rcx * 2]    ; &idRangeOffset[i]
    movzx eax, word [r11]
    rol ax, 8                   ; ro
    test eax, eax
    jnz .indirect

    lea eax, [esi + r8d]
    and eax, 0xFFFF
    cmp eax, [rdi + TF_NUM_GLYPHS]
    jae .notdef
    ret

.indirect:
    mov edx, esi
    sub edx, r9d
    lea r11, [r11 + rax]
    lea rax, [r11 + rdx * 2]
    ; Bounds-check indirect glyphIdArray read against SFNT buffer
    mov rcx, [rdi + TF_DATA]
    cmp rax, rcx
    jb .notdef
    add rcx, [rdi + TF_SIZE_BYTES]
    lea rdx, [rax + 2]
    cmp rdx, rcx
    ja .notdef
    movzx eax, word [rax]
    rol ax, 8
    test eax, eax
    jz .notdef
    add eax, r8d
    and eax, 0xFFFF
    cmp eax, [rdi + TF_NUM_GLYPHS]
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
    test r8, r8
    jz .zero
    mov ecx, [rel g_ttf_num_hmetrics]
    test ecx, ecx
    jz .zero
    cmp edi, ecx
    jb .idx_ok
    lea edi, [ecx - 1]
.idx_ok:
    mov eax, edi
    shl rax, 2
    add rax, 2
    cmp rax, [rel g_ttf_hmtx_len]
    ja .zero
    movzx eax, word [r8 + rdi * 4]
    rol ax, 8                   ; advanceWidth (font units)
    test eax, eax
    jz .zero
    imul eax, esi
    mov ecx, [rel g_ttf_units_per_em]
    test ecx, ecx
    jz .zero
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
    cmp edx, TTF_MAX_POINTS
    jae .done
    test ecx, ecx
    jz .ep_ok
    cmp edx, r15d
    jb .done                    ; reject non-monotonic endPtsOfContours
.ep_ok:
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

    ; Compute advance width in pixels & ascent_px for baseline alignment
    mov edi, esi
    mov esi, edx
    call _ttf_glyph_advance_px
    mov r8, [rbp - 48]
    mov [r8 + TSLOT_ADV], eax
    mov eax, [rel g_ttf_ascent]
    imul eax, [rbp - 56]
    cdq
    idiv dword [rel g_ttf_units_per_em]
    mov [r8 + TSLOT_ASCENT], eax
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
    ; Search primary + fallback fonts (0..g_ttf_font_cnt-1) for first non-zero glyphId!
    push r14
    push r15
    lea r14, [rel g_ttf_fonts]
    mov r15d, [rel g_ttf_font_cnt]
    xor ecx, ecx                ; font_idx = 0
.fb_loop:
    cmp ecx, r15d
    jae .fb_miss
    imul rax, rcx, TF_STRUCT_SIZE
    lea rdi, [r14 + rax]
    cmp dword [rdi + TF_ACTIVE], 0
    je .fb_next
    push rcx
    push rdi
    mov esi, r12d               ; codepoint
    call _ttf_find_glyph_in_font
    pop rdi
    pop rcx
    test eax, eax
    jnz .fb_hit
.fb_next:
    inc ecx
    jmp .fb_loop
.fb_miss:
    xor eax, eax                ; chosen glyph_id = 0 (.notdef)
    mov rdx, r14                ; chosen font_ptr = primary slot 0
    jmp .fb_done
.fb_hit:
    mov rdx, rdi                ; font_ptr that has this glyph!
.fb_done:
    push rax                    ; save glyph_id
    mov rdi, rdx
    call _ttf_bind_font
    pop rsi                     ; glyph_id
    mov rdi, rbx                ; slot_ptr
    mov edx, r13d               ; px_size
    call _ttf_rasterize_slot
    pop r15
    pop r14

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
; Decodes real UTF-8 codepoints (1/2/3/4-byte sequences) with graceful fallback
; for legacy ISO-8859-1 / CP1252 single bytes.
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
    mov r13d, esi               ; rem_len
    mov edi, edx
    call _ttf_clamp_px
    mov r14d, eax               ; px_size
    xor ebx, ebx                ; total_w = 0

.loop:
    test r13d, r13d
    jle .done
    mov rdi, r12
    movsxd rsi, r13d
    call utf8_decode_next       ; eax = codepoint, edx = consumed
    test edx, edx
    jle .done
    add r12, rdx
    sub r13d, edx
    mov edi, eax
    mov esi, r14d
    call _ttf_get_glyph_slot
    add ebx, [rax + TSLOT_ADV]
    jmp .loop

.done:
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

    ; dst_y0 = draw_y + slot->ascent_px + yoff
    mov eax, [rbx + TSLOT_ASCENT]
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
