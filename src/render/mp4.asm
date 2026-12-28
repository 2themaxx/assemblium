; src/render/mp4.asm - Pure x86-64 ISO-BMFF MP4 Demuxer & Multi-Slot Media Engine
; Parses ftyp, moov, trak, mdia (mdhd, hdlr), minf, stbl (stsd/avcC, stts, stsc,
; stsz, stco/co64, stss), mdat; decodes H.264/AVC Baseline video frames + PTS-synced
; audio chunks across up to 4 concurrent <video>/<audio> slots with play/pause/seek/mute.
; Zero C, zero libc, zero external libraries.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern sys_now_us
extern h264_init_avcc, h264_decode_nal_stream, h264_reset, h264_get_dims
extern audio_dec_mp4_chunk, audio_dec_push_alsa

; ============================================================================
; Constants & Struct Layouts
; ============================================================================
%define MP4_MAX_SLOTS           4
%define MP4_MAX_VSAMPS          65536
%define MP4_MAX_ACHUNKS         32768
%define MP4_PCM_BUF_SIZE        65536   ; 16384 stereo s16le frames

; MP4Slot struct (256 bytes, shift by 8)
%define MS_ACTIVE               0       ; dword
%define MS_PLAYING              4       ; dword
%define MS_MUTED                8       ; dword
%define MS_ENDED                12      ; dword
%define MS_CUR_MS               16      ; dword
%define MS_DUR_MS               20      ; dword
%define MS_WIDTH                24      ; dword
%define MS_HEIGHT               28      ; dword
%define MS_FRAME_IDX            32      ; dword
%define MS_FRAME_CNT            36      ; dword
%define MS_HAS_AUDIO            40      ; dword
%define MS_AUDIO_PLAYED         44      ; dword
%define MS_ACHUNK_IDX           48      ; dword
%define MS_ACHUNK_CNT           52      ; dword
%define MS_AUDIO_FOURCC         56      ; dword (BE)
%define MS_AUDIO_CH             60      ; dword
%define MS_AUDIO_RATE           64      ; dword
%define MS_AUDIO_BITS           68      ; dword
%define MS_DATA_PTR             72      ; qword
%define MS_DATA_ALLOC           80      ; qword
%define MS_DATA_LEN             88      ; qword
%define MS_AVCC_PTR             96      ; qword
%define MS_AVCC_LEN             104     ; dword
%define MS_VSAMPS_PTR           112     ; qword
%define MS_VSAMPS_ALLOC         120     ; qword
%define MS_ACHUNKS_PTR          128     ; qword
%define MS_ACHUNKS_ALLOC        136     ; qword
%define MS_IMG_PIXELS           144     ; qword
%define MS_IMG_ASSET            152     ; qword
%define MS_LAST_TICK_US         160     ; qword
%define MS_PCM_BUF              168     ; qword
%define MS_PCM_ALLOC            176     ; qword
%define MS_SIZE                 256

; Video sample index entry (24 bytes)
%define VS_OFFSET               0       ; qword
%define VS_SIZE                 8       ; dword
%define VS_PTS_MS               12      ; dword
%define VS_DUR_MS               16      ; dword
%define VS_IS_KF                20      ; dword
%define VS_STRIDE               24

; Audio chunk index entry (24 bytes)
%define AC_OFFSET               0       ; qword
%define AC_BYTES                8       ; dword
%define AC_PTS_MS               12      ; dword
%define AC_SAMPLES              16      ; dword
%define AC_STRIDE               24

; Temporary TrakParse struct on stack (160 bytes)
%define TP_HANDLER              0       ; dword ('vide' or 'soun')
%define TP_TIMESCALE            4       ; dword
%define TP_DURATION             8       ; qword
%define TP_STSD_PTR             16      ; qword
%define TP_STSD_LEN             24      ; dword
%define TP_STTS_PTR             32      ; qword
%define TP_STTS_LEN             40      ; dword
%define TP_STSC_PTR             48      ; qword
%define TP_STSC_LEN             56      ; dword
%define TP_STSZ_PTR             64      ; qword
%define TP_STSZ_LEN             72      ; dword
%define TP_STCO_PTR             80      ; qword
%define TP_STCO_LEN             88      ; dword
%define TP_CO64_PTR             96      ; qword
%define TP_CO64_LEN             104     ; dword
%define TP_STSS_PTR             112     ; qword
%define TP_STSS_LEN             120     ; dword
%define TP_SIZE                 160

; Big-endian FourCC constants
%define FCC_FTYP                0x66747970
%define FCC_MOOV                0x6D6F6F76
%define FCC_TRAK                0x7472616B
%define FCC_MDIA                0x6D646961
%define FCC_MDHD                0x6D646864
%define FCC_HDLR                0x68646C72
%define FCC_MINF                0x6D696E66
%define FCC_STBL                0x7374626C
%define FCC_STSD                0x73747364
%define FCC_STTS                0x73747473
%define FCC_STSC                0x73747363
%define FCC_STSZ                0x7374737A
%define FCC_STCO                0x7374636F
%define FCC_CO64                0x636F3634
%define FCC_STSS                0x73747373
%define FCC_VIDE                0x76696465
%define FCC_SOUN                0x736F756E
%define FCC_AVC1                0x61766331
%define FCC_AVC3                0x61766333
%define FCC_AVCC                0x61766343

section .bss
align 8
g_mp4_slots:    resb (MP4_MAX_SLOTS * MS_SIZE)
g_mp4_cur_h264: resd 1
                resd 1

section .text

global mp4_is_mp4, mp4_decode, mp4_tick_videos, mp4_reset_videos
global mp4_video_control, mp4_video_get_state

; ============================================================================
; Internal: mp4_read_box(rdi=ptr, rsi=end)
; -> rax = hdr_size (8 or 16, 0 on err), rdx = total_box_size, ecx = fourcc_be
; ============================================================================
mp4_read_box:
    lea rax, [rdi + 8]
    cmp rax, rsi
    ja .err
    mov edx, [rdi]
    bswap edx                   ; 32-bit size
    mov ecx, [rdi + 4]
    bswap ecx                   ; fourcc BE
    test edx, edx
    jz .to_end
    cmp edx, 1
    je .ext64
    cmp edx, 8
    jb .err
    mov eax, 8
    jmp .bounds
.to_end:
    mov rdx, rsi
    sub rdx, rdi
    mov eax, 8
    jmp .bounds
.ext64:
    lea rax, [rdi + 16]
    cmp rax, rsi
    ja .err
    mov rdx, [rdi + 8]
    bswap rdx
    cmp rdx, 16
    jb .err
    mov eax, 16
.bounds:
    mov r8, rsi
    sub r8, rdi
    cmp rdx, r8
    ja .err
    ret
.err:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    ret

; ============================================================================
; mp4_is_mp4(rdi=data, rsi=len) -> rax (1 if ftyp box present, 0 otherwise)
; ============================================================================
mp4_is_mp4:
    test rdi, rdi
    jz .no
    cmp rsi, 12
    jb .no
    push rbx
    push r12
    mov rbx, rdi
    lea r12, [rdi + rsi]
    xor r9d, r9d                ; inspect up to 4 leading boxes
.loop:
    cmp r9d, 4
    jae .not_found
    cmp rbx, r12
    jae .not_found
    mov rdi, rbx
    mov rsi, r12
    call mp4_read_box
    test rax, rax
    jz .not_found
    cmp ecx, FCC_FTYP
    je .found
    add rbx, rdx
    inc r9d
    jmp .loop
.found:
    mov eax, 1
    pop r12
    pop rbx
    ret
.not_found:
    pop r12
    pop rbx
.no:
    xor eax, eax
    ret

; ============================================================================
; Internal: mp4_free_slot(rdi=slot_ptr)
; Frees all buffers owned by a single slot and zeroes it.
; ============================================================================
mp4_free_slot:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + MS_DATA_PTR]
    mov rsi, [rbx + MS_DATA_ALLOC]
    test rdi, rdi
    jz .f1
    call mem_free_pages
.f1:
    mov rdi, [rbx + MS_VSAMPS_PTR]
    mov rsi, [rbx + MS_VSAMPS_ALLOC]
    test rdi, rdi
    jz .f2
    call mem_free_pages
.f2:
    mov rdi, [rbx + MS_ACHUNKS_PTR]
    mov rsi, [rbx + MS_ACHUNKS_ALLOC]
    test rdi, rdi
    jz .f3
    call mem_free_pages
.f3:
    mov rdi, [rbx + MS_PCM_BUF]
    mov rsi, [rbx + MS_PCM_ALLOC]
    test rdi, rdi
    jz .clr
    call mem_free_pages
.clr:
    mov rdi, rbx
    mov esi, MS_SIZE
    call mem_zero
    pop rbx
    ret

; ============================================================================
; mp4_reset_videos() -> void
; Releases all 4 slots and resets the H.264 decoder.
; ============================================================================
mp4_reset_videos:
    push rbx
    push r12
    lea rbx, [rel g_mp4_slots]
    xor r12d, r12d
.loop:
    cmp r12d, MP4_MAX_SLOTS
    jae .done
    mov rdi, rbx
    call mp4_free_slot
    add rbx, MS_SIZE
    inc r12d
    jmp .loop
.done:
    mov dword [rel g_mp4_cur_h264], -1
    call h264_reset
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mp4_parse_stbl(rdi=tp, rsi=ptr, rdx=end)
; ============================================================================
mp4_parse_stbl:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
.loop:
    cmp r12, r13
    jae .done
    mov rdi, r12
    mov rsi, r13
    call mp4_read_box
    test rax, rax
    jz .done
    lea r8, [r12 + rax]         ; payload ptr
    mov r9, rdx
    sub r9, rax                 ; payload len
    cmp ecx, FCC_STSD
    je .b_stsd
    cmp ecx, FCC_STTS
    je .b_stts
    cmp ecx, FCC_STSC
    je .b_stsc
    cmp ecx, FCC_STSZ
    je .b_stsz
    cmp ecx, FCC_STCO
    je .b_stco
    cmp ecx, FCC_CO64
    je .b_co64
    cmp ecx, FCC_STSS
    je .b_stss
    jmp .next
.b_stsd:
    mov [rbx + TP_STSD_PTR], r8
    mov [rbx + TP_STSD_LEN], r9d
    jmp .next
.b_stts:
    mov [rbx + TP_STTS_PTR], r8
    mov [rbx + TP_STTS_LEN], r9d
    jmp .next
.b_stsc:
    mov [rbx + TP_STSC_PTR], r8
    mov [rbx + TP_STSC_LEN], r9d
    jmp .next
.b_stsz:
    mov [rbx + TP_STSZ_PTR], r8
    mov [rbx + TP_STSZ_LEN], r9d
    jmp .next
.b_stco:
    mov [rbx + TP_STCO_PTR], r8
    mov [rbx + TP_STCO_LEN], r9d
    jmp .next
.b_co64:
    mov [rbx + TP_CO64_PTR], r8
    mov [rbx + TP_CO64_LEN], r9d
    jmp .next
.b_stss:
    mov [rbx + TP_STSS_PTR], r8
    mov [rbx + TP_STSS_LEN], r9d
.next:
    add r12, rdx
    jmp .loop
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mp4_parse_mdia(rdi=tp, rsi=ptr, rdx=end)
; ============================================================================
mp4_parse_mdia:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
.loop:
    cmp r12, r13
    jae .done
    mov rdi, r12
    mov rsi, r13
    call mp4_read_box
    test rax, rax
    jz .done
    lea r8, [r12 + rax]
    mov r9, rdx
    sub r9, rax
    mov r14, rdx                ; save box_size
    cmp ecx, FCC_MDHD
    je .b_mdhd
    cmp ecx, FCC_HDLR
    je .b_hdlr
    cmp ecx, FCC_MINF
    je .b_minf
    jmp .next

.b_mdhd:
    cmp r9, 24
    jb .next
    movzx eax, byte [r8]        ; version
    cmp al, 1
    je .mdhd_v1
    mov eax, [r8 + 12]
    bswap eax
    mov [rbx + TP_TIMESCALE], eax
    mov eax, [r8 + 16]
    bswap eax
    mov [rbx + TP_DURATION], rax
    jmp .next
.mdhd_v1:
    cmp r9, 36
    jb .next
    mov eax, [r8 + 20]
    bswap eax
    mov [rbx + TP_TIMESCALE], eax
    mov rax, [r8 + 24]
    bswap rax
    mov [rbx + TP_DURATION], rax
    jmp .next

.b_hdlr:
    cmp r9, 12
    jb .next
    mov eax, [r8 + 8]
    bswap eax
    mov [rbx + TP_HANDLER], eax
    jmp .next

.b_minf:
    ; Scan minf children for stbl
    push r12
    push r13
    mov r12, r8
    lea r13, [r8 + r9]
.minf_loop:
    cmp r12, r13
    jae .minf_done
    mov rdi, r12
    mov rsi, r13
    call mp4_read_box
    test rax, rax
    jz .minf_done
    cmp ecx, FCC_STBL
    jne .minf_next
    mov rdi, rbx
    lea rsi, [r12 + rax]
    lea rdx, [r12 + rdx]
    push rdx
    call mp4_parse_stbl
    pop rdx
    jmp .minf_done
.minf_next:
    add r12, rdx
    jmp .minf_loop
.minf_done:
    pop r13
    pop r12

.next:
    add r12, r14
    jmp .loop
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mp4_get_chunk_off(rdi=tp, esi=chunk_0b) -> rax (offset or -1)
; ============================================================================
mp4_get_chunk_off:
    mov r8, [rdi + TP_STCO_PTR]
    test r8, r8
    jz .try_co64
    cmp dword [rdi + TP_STCO_LEN], 8
    jb .err
    mov eax, [r8 + 4]
    bswap eax
    cmp esi, eax
    jae .err
    lea ecx, [esi*4 + 8]
    add ecx, 4
    cmp ecx, [rdi + TP_STCO_LEN]
    ja .err
    mov eax, [r8 + 8 + rsi*4]
    bswap eax
    ret
.try_co64:
    mov r8, [rdi + TP_CO64_PTR]
    test r8, r8
    jz .err
    cmp dword [rdi + TP_CO64_LEN], 8
    jb .err
    mov eax, [r8 + 4]
    bswap eax
    cmp esi, eax
    jae .err
    lea ecx, [esi*8 + 8]
    add ecx, 8
    cmp ecx, [rdi + TP_CO64_LEN]
    ja .err
    mov rax, [r8 + 8 + rsi*8]
    bswap rax
    ret
.err:
    mov rax, -1
    ret

; ============================================================================
; Internal: mp4_get_chunk_cnt(rdi=tp) -> eax
; ============================================================================
mp4_get_chunk_cnt:
    mov r8, [rdi + TP_STCO_PTR]
    test r8, r8
    jz .c64
    cmp dword [rdi + TP_STCO_LEN], 8
    jb .ret0
    mov eax, [r8 + 4]
    bswap eax
    ret
.c64:
    mov r8, [rdi + TP_CO64_PTR]
    test r8, r8
    jz .ret0
    cmp dword [rdi + TP_CO64_LEN], 8
    jb .ret0
    mov eax, [r8 + 4]
    bswap eax
    ret
.ret0:
    xor eax, eax
    ret

; ============================================================================
; Internal: mp4_build_video_track(rdi=slot, rsi=tp) -> rax (0 ok, -1 err)
; Extracts avcC from stsd and builds flat VSamp array in slot.
; ============================================================================
mp4_build_video_track:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; [rsp+0]  = sample_count
    ; [rsp+4]  = chunk_count
    ; [rsp+8]  = stsc_cnt
    ; [rsp+16] = cur_dts (qword)
    ; [rsp+24] = timescale (d)

    mov rbx, rdi                ; slot
    mov r12, rsi                ; tp

    ; 1. Parse stsd -> find avc1/avc3 -> find avcC
    mov r8, [r12 + TP_STSD_PTR]
    test r8, r8
    jz .fail
    mov r9d, [r12 + TP_STSD_LEN]
    cmp r9d, 16
    jb .fail
    lea r13, [r8 + 8]           ; first sample entry box
    lea r14, [r8 + r9]          ; stsd end

    mov rdi, r13
    mov rsi, r14
    call mp4_read_box
    test rax, rax
    jz .fail
    cmp ecx, FCC_AVC1
    je .avc_ent
    cmp ecx, FCC_AVC3
    jne .fail
.avc_ent:
    ; VisualSampleEntry has 86 bytes before child boxes (8B hdr + 78B fields)
    cmp rdx, 86 + 8
    jb .fail
    ; Save fallback width/height from VisualSampleEntry (+32, +34)
    movzx eax, word [r13 + 32]
    rol ax, 8
    mov [rbx + MS_WIDTH], eax
    movzx eax, word [r13 + 34]
    rol ax, 8
    mov [rbx + MS_HEIGHT], eax

    lea r14, [r13 + rdx]        ; entry end
    add r13, 86                 ; first child box inside avc1
.avcc_scan:
    cmp r13, r14
    jae .fail
    mov rdi, r13
    mov rsi, r14
    call mp4_read_box
    test rax, rax
    jz .fail
    cmp ecx, FCC_AVCC
    je .got_avcc
    add r13, rdx
    jmp .avcc_scan

.got_avcc:
    lea r8, [r13 + rax]
    sub rdx, rax
    mov [rbx + MS_AVCC_PTR], r8
    mov [rbx + MS_AVCC_LEN], edx

    ; 2. Parse stsz -> sample_count & allocate VSamp table
    mov r8, [r12 + TP_STSZ_PTR]
    test r8, r8
    jz .fail
    cmp dword [r12 + TP_STSZ_LEN], 12
    jb .fail
    mov r14d, [r8 + 4]
    bswap r14d                  ; uniform_size
    mov r15d, [r8 + 8]
    bswap r15d                  ; sample_count
    test r15d, r15d
    jz .fail
    cmp r15d, MP4_MAX_VSAMPS
    jbe .sc_ok
    mov r15d, MP4_MAX_VSAMPS
.sc_ok:
    mov [rsp + 0], r15d
    mov [rbx + MS_FRAME_CNT], r15d

    imul rax, r15, VS_STRIDE
    add rax, 4095
    and rax, ~4095
    mov [rbx + MS_VSAMPS_ALLOC], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + MS_VSAMPS_PTR], rax
    mov r13, rax                ; vsamps

    ; Populate sizes from stsz
    mov r8, [r12 + TP_STSZ_PTR]
    mov r9d, [r12 + TP_STSZ_LEN]
    xor ecx, ecx
.sz_loop:
    cmp ecx, r15d
    jae .do_stsc
    mov eax, r14d
    test eax, eax
    jnz .sz_store
    lea edx, [ecx*4 + 16]
    cmp edx, r9d
    ja .fail
    mov eax, [r8 + 12 + rcx*4]
    bswap eax
.sz_store:
    imul rdx, rcx, VS_STRIDE
    mov [r13 + rdx + VS_SIZE], eax
    inc ecx
    jmp .sz_loop

.do_stsc:
    ; 3. Resolve sample offsets via stsc + stco/co64
    mov rdi, r12
    call mp4_get_chunk_cnt
    test eax, eax
    jz .fail
    mov [rsp + 4], eax          ; chunk_cnt

    mov r8, [r12 + TP_STSC_PTR]
    test r8, r8
    jz .fail
    cmp dword [r12 + TP_STSC_LEN], 8
    jb .fail
    mov eax, [r8 + 4]
    bswap eax
    test eax, eax
    jz .fail
    mov [rsp + 8], eax          ; stsc_cnt

    xor r14d, r14d              ; stsc_idx = 0
    xor r15d, r15d              ; sample_idx = 0
    xor ecx, ecx                ; chunk_0b = 0
.ch_loop:
    cmp ecx, [rsp + 4]
    jae .do_stts
    cmp r15d, [rsp + 0]
    jae .do_stts

    ; Advance stsc_idx while stsc[idx+1].first_chunk <= chunk_0b + 1
    lea edx, [ecx + 1]          ; chunk_1b
    mov r8, [r12 + TP_STSC_PTR]
.stsc_adv:
    lea eax, [r14d + 1]
    cmp eax, [rsp + 8]
    jae .stsc_ready
    imul r9d, eax, 12
    add r9d, 20
    cmp r9d, [r12 + TP_STSC_LEN]
    ja .stsc_ready
    imul r9d, eax, 12
    mov r10d, [r8 + 8 + r9]
    bswap r10d                  ; next first_chunk
    cmp edx, r10d
    jb .stsc_ready
    inc r14d
    jmp .stsc_adv

.stsc_ready:
    imul r9d, r14d, 12
    mov r10d, [r8 + 8 + r9 + 4]
    bswap r10d                  ; samples_per_chunk

    push rcx
    push r10
    mov rdi, r12
    mov esi, ecx
    call mp4_get_chunk_off
    pop r10
    pop rcx
    test rax, rax
    js .fail
    mov r11, rax                ; cur_off

.spc_loop:
    test r10d, r10d
    jz .ch_next
    cmp r15d, [rsp + 0]
    jae .ch_next
    imul rdx, r15, VS_STRIDE
    mov [r13 + rdx + VS_OFFSET], r11
    mov eax, [r13 + rdx + VS_SIZE]
    add r11, rax
    inc r15d
    dec r10d
    jmp .spc_loop

.ch_next:
    inc ecx
    jmp .ch_loop

.do_stts:
    ; 4. Compute PTS & duration (ms) from stts + mdhd timescale
    mov eax, [r12 + TP_TIMESCALE]
    test eax, eax
    jnz .ts_ok
    mov eax, 1000
.ts_ok:
    mov [rsp + 24], eax         ; timescale
    mov qword [rsp + 16], 0     ; cur_dts_ticks
    xor r15d, r15d              ; sample_idx

    mov r8, [r12 + TP_STTS_PTR]
    test r8, r8
    jz .stts_done
    cmp dword [r12 + TP_STTS_LEN], 8
    jb .stts_done
    mov r14d, [r8 + 4]
    bswap r14d                  ; stts entry count
    xor ecx, ecx                ; e = 0
.stts_e:
    cmp ecx, r14d
    jae .stts_done
    cmp r15d, [rsp + 0]
    jae .stts_done
    lea eax, [ecx*8 + 16]
    cmp eax, [r12 + TP_STTS_LEN]
    ja .stts_done
    mov r9d, [r8 + 8 + rcx*8]
    bswap r9d                   ; cnt
    mov r10d, [r8 + 12 + rcx*8]
    bswap r10d                  ; delta
    ; dur_ms = (delta * 1000) / timescale
    mov eax, r10d
    imul rax, 1000
    xor edx, edx
    mov r11d, [rsp + 24]
    div r11
    mov r11d, eax               ; dur_ms

.stts_k:
    test r9d, r9d
    jz .stts_en
    cmp r15d, [rsp + 0]
    jae .stts_done
    mov rax, [rsp + 16]
    imul rax, 1000
    xor edx, edx
    push rcx
    mov ecx, [rsp + 24 + 8]
    div rcx
    pop rcx
    imul rdx, r15, VS_STRIDE
    mov [r13 + rdx + VS_PTS_MS], eax
    mov [r13 + rdx + VS_DUR_MS], r11d
    mov eax, r10d
    add [rsp + 16], rax
    inc r15d
    dec r9d
    jmp .stts_k
.stts_en:
    inc ecx
    jmp .stts_e

.stts_done:
    ; Total duration in ms = (cur_dts_ticks * 1000) / timescale
    mov rax, [rsp + 16]
    imul rax, 1000
    xor edx, edx
    mov ecx, [rsp + 24]
    div rcx
    mov [rbx + MS_DUR_MS], eax

    ; 5. Mark keyframes from stss (if absent, all samples are keyframes)
    mov r8, [r12 + TP_STSS_PTR]
    test r8, r8
    jz .all_kf
    cmp dword [r12 + TP_STSS_LEN], 8
    jb .all_kf
    mov r14d, [r8 + 4]
    bswap r14d                  ; stss_cnt
    xor ecx, ecx
.kf_loop:
    cmp ecx, r14d
    jae .kf0
    lea eax, [ecx*4 + 12]
    cmp eax, [r12 + TP_STSS_LEN]
    ja .kf0
    mov eax, [r8 + 8 + rcx*4]
    bswap eax
    test eax, eax
    jz .kf_n
    dec eax
    cmp eax, [rsp + 0]
    jae .kf_n
    imul rdx, rax, VS_STRIDE
    mov dword [r13 + rdx + VS_IS_KF], 1
.kf_n:
    inc ecx
    jmp .kf_loop
.all_kf:
    xor ecx, ecx
.akf_l:
    cmp ecx, [rsp + 0]
    jae .kf0
    imul rdx, rcx, VS_STRIDE
    mov dword [r13 + rdx + VS_IS_KF], 1
    inc ecx
    jmp .akf_l
.kf0:
    mov dword [r13 + VS_IS_KF], 1

    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: mp4_build_audio_track(rdi=slot, rsi=tp) -> rax (0 ok, -1 skip)
; Indexes audio track by chunks for O(1) PTS-synced audio decoding.
; ============================================================================
mp4_build_audio_track:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    ; [rsp+0]  = chunk_cnt
    ; [rsp+4]  = stsc_cnt
    ; [rsp+8]  = uniform_sz
    ; [rsp+12] = total_samples
    ; [rsp+16] = timescale
    ; [rsp+20] = sample_delta (avg/first from stts)
    ; [rsp+24] = cur_ticks (qword)
    ; [rsp+32] = cur_sample_idx (d)

    mov rbx, rdi
    mov r12, rsi

    ; 1. Parse stsd AudioSampleEntry
    mov r8, [r12 + TP_STSD_PTR]
    test r8, r8
    jz .fail
    mov r9d, [r12 + TP_STSD_LEN]
    cmp r9d, 44
    jb .fail
    lea r13, [r8 + 8]           ; entry start
    mov eax, [r13 + 4]
    bswap eax                   ; audio FourCC BE
    mov [rbx + MS_AUDIO_FOURCC], eax

    movzx eax, word [r13 + 24]
    rol ax, 8
    cmp eax, 1
    je .ch_ok
    mov eax, 2
.ch_ok:
    mov [rbx + MS_AUDIO_CH], eax

    movzx eax, word [r13 + 26]
    rol ax, 8
    test eax, eax
    jnz .bits_ok
    mov eax, 16
.bits_ok:
    mov [rbx + MS_AUDIO_BITS], eax

    mov eax, [r13 + 32]
    bswap eax
    shr eax, 16
    test eax, eax
    jnz .sr_ok
    mov eax, 44100
.sr_ok:
    mov [rbx + MS_AUDIO_RATE], eax

    ; 2. Chunk count & stsz
    mov rdi, r12
    call mp4_get_chunk_cnt
    test eax, eax
    jz .fail
    cmp eax, MP4_MAX_ACHUNKS
    jbe .cc_ok
    mov eax, MP4_MAX_ACHUNKS
.cc_ok:
    mov [rsp + 0], eax

    mov r8, [r12 + TP_STSZ_PTR]
    test r8, r8
    jz .fail
    cmp dword [r12 + TP_STSZ_LEN], 12
    jb .fail
    mov eax, [r8 + 4]
    bswap eax                   ; uniform_sz
    ; Handle QuickTime PCM uniform_sz == 1 -> ch * (bits/8)
    cmp eax, 1
    jne .usz_ok
    mov ecx, [rbx + MS_AUDIO_FOURCC]
    cmp ecx, 0x736F7774         ; sowt
    je .fix_usz
    cmp ecx, 0x74776F73         ; twos
    je .fix_usz
    cmp ecx, 0x6C70636D         ; lpcm
    je .fix_usz
    cmp ecx, 0x6970636D         ; ipcm
    jne .usz_ok
.fix_usz:
    mov eax, [rbx + MS_AUDIO_BITS]
    shr eax, 3
    imul eax, [rbx + MS_AUDIO_CH]
.usz_ok:
    mov [rsp + 8], eax
    mov eax, [r8 + 8]
    bswap eax
    mov [rsp + 12], eax         ; total_samples

    ; stts first delta (for fast chunk PTS)
    mov eax, [r12 + TP_TIMESCALE]
    test eax, eax
    jnz .ats_ok
    mov eax, [rbx + MS_AUDIO_RATE]
.ats_ok:
    mov [rsp + 16], eax
    mov dword [rsp + 20], 1
    mov r8, [r12 + TP_STTS_PTR]
    test r8, r8
    jz .alloc_ac
    cmp dword [r12 + TP_STTS_LEN], 16
    jb .alloc_ac
    mov eax, [r8 + 12]
    bswap eax
    test eax, eax
    jz .alloc_ac
    mov [rsp + 20], eax

.alloc_ac:
    mov r8, [r12 + TP_STSC_PTR]
    test r8, r8
    jz .fail
    cmp dword [r12 + TP_STSC_LEN], 8
    jb .fail
    mov eax, [r8 + 4]
    bswap eax
    test eax, eax
    jz .fail
    mov [rsp + 4], eax          ; stsc_cnt

    mov eax, [rsp + 0]
    imul rax, AC_STRIDE
    add rax, 4095
    and rax, ~4095
    mov [rbx + MS_ACHUNKS_ALLOC], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + MS_ACHUNKS_PTR], rax
    mov r13, rax

    ; Allocate PCM scratch buffer
    mov rdi, MP4_PCM_BUF_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + MS_PCM_BUF], rax
    mov qword [rbx + MS_PCM_ALLOC], MP4_PCM_BUF_SIZE

    mov qword [rsp + 24], 0     ; cur_ticks
    mov dword [rsp + 32], 0     ; cur_sample_idx
    xor r14d, r14d              ; stsc_idx
    xor ecx, ecx                ; chunk_0b
.loop:
    cmp ecx, [rsp + 0]
    jae .done_chunks
    lea edx, [ecx + 1]
    mov r8, [r12 + TP_STSC_PTR]
.adv:
    lea eax, [r14d + 1]
    cmp eax, [rsp + 4]
    jae .ready
    imul r9d, eax, 12
    add r9d, 20
    cmp r9d, [r12 + TP_STSC_LEN]
    ja .ready
    imul r9d, eax, 12
    mov r10d, [r8 + 8 + r9]
    bswap r10d
    cmp edx, r10d
    jb .ready
    inc r14d
    jmp .adv
.ready:
    imul r9d, r14d, 12
    mov r10d, [r8 + 8 + r9 + 4]
    bswap r10d                  ; spc (samples in chunk)

    push rcx
    push r10
    mov rdi, r12
    mov esi, ecx
    call mp4_get_chunk_off
    pop r10
    pop rcx
    test rax, rax
    js .fail
    mov r11, rax                ; chunk file offset

    ; Compute chunk byte_size
    mov eax, [rsp + 8]          ; uniform_sz
    test eax, eax
    jz .var_sz
    imul eax, r10d
    jmp .store_ch
.var_sz:
    xor eax, eax
    mov r8, [r12 + TP_STSZ_PTR]
    mov r9d, [rsp + 32]         ; start sample
    xor r15d, r15d
.vsz_l:
    cmp r15d, r10d
    jae .store_ch
    lea edx, [r9d + r15d]
    cmp edx, [rsp + 12]
    jae .store_ch
    lea edi, [edx*4 + 16]
    cmp edi, [r12 + TP_STSZ_LEN]
    ja .store_ch
    mov edi, [r8 + 12 + rdx*4]
    bswap edi
    add eax, edi
    inc r15d
    jmp .vsz_l

.store_ch:
    imul rdx, rcx, AC_STRIDE
    mov [r13 + rdx + AC_OFFSET], r11
    mov [r13 + rdx + AC_BYTES], eax
    mov [r13 + rdx + AC_SAMPLES], r10d
    ; pts_ms = (cur_ticks * 1000) / timescale
    mov rax, [rsp + 24]
    imul rax, 1000
    push rdx
    xor edx, edx
    mov r15d, [rsp + 16 + 8]
    div r15
    pop rdx
    mov [r13 + rdx + AC_PTS_MS], eax

    add [rsp + 32], r10d
    mov eax, r10d
    mov r15d, [rsp + 20]
    imul rax, r15
    add [rsp + 24], rax

    inc ecx
    jmp .loop

.done_chunks:
    mov eax, [rsp + 0]
    mov [rbx + MS_ACHUNK_CNT], eax
    mov dword [rbx + MS_HAS_AUDIO], 1
    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: mp4_decode_sample(rdi=slot, esi=slot_idx, edx=sample_idx, rcx=out_bgra)
; -> rax (0 ok, -1 err)
; ============================================================================
mp4_decode_sample:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12d, esi               ; slot_idx
    mov r13d, edx               ; sample_idx
    mov r14, rcx                ; out_bgra (may be NULL)

    cmp r13d, [rbx + MS_FRAME_CNT]
    jae .fail

    ; Ensure H.264 decoder is configured for this slot
    cmp [rel g_mp4_cur_h264], r12d
    je .h264_ok
    mov rdi, [rbx + MS_AVCC_PTR]
    mov esi, [rbx + MS_AVCC_LEN]
    call h264_init_avcc
    test rax, rax
    jnz .fail
    mov [rel g_mp4_cur_h264], r12d

.h264_ok:
    mov r8, [rbx + MS_VSAMPS_PTR]
    imul rax, r13, VS_STRIDE
    mov r9, [r8 + rax + VS_OFFSET]
    mov esi, [r8 + rax + VS_SIZE]
    test esi, esi
    jz .fail
    ; Bounds check against copied MP4 buffer
    lea rcx, [r9 + rsi]
    cmp rcx, [rbx + MS_DATA_LEN]
    ja .fail

    mov rdi, [rbx + MS_DATA_PTR]
    add rdi, r9
    mov rdx, r14
    mov ecx, [rbx + MS_WIDTH]
    mov r8d, [rbx + MS_HEIGHT]
    call h264_decode_nal_stream
    jmp .out
.fail:
    mov rax, -1
.out:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mp4_push_audio_chunk(rdi=slot, esi=chunk_idx) -> eax (frames decoded)
; Decodes one audio chunk into slot's PCM buffer and pushes to ALSA if unmuted.
; ============================================================================
mp4_push_audio_chunk:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    cmp dword [rbx + MS_HAS_AUDIO], 0
    je .ret0
    cmp esi, [rbx + MS_ACHUNK_CNT]
    jae .ret0
    mov r12, [rbx + MS_PCM_BUF]
    test r12, r12
    jz .ret0

    mov r8, [rbx + MS_ACHUNKS_PTR]
    imul rax, rsi, AC_STRIDE
    mov r9, [r8 + rax + AC_OFFSET]
    mov edx, [r8 + rax + AC_BYTES]
    test edx, edx
    jz .ret0
    lea rcx, [r9 + rdx]
    cmp rcx, [rbx + MS_DATA_LEN]
    ja .ret0

    mov rsi, [rbx + MS_DATA_PTR]
    add rsi, r9                 ; sample_ptr

    ; Handle mono s16le (sowt/lpcm/ipcm) upmix cleanly if audio_ch == 1
    cmp dword [rbx + MS_AUDIO_CH], 1
    jne .call_dec
    mov eax, [rbx + MS_AUDIO_FOURCC]
    cmp eax, 0x736F7774         ; sowt
    je .mono_s16
    cmp eax, 0x6C70636D         ; lpcm
    je .mono_s16
    cmp eax, 0x6970636D         ; ipcm
    jne .call_dec
.mono_s16:
    shr edx, 1                  ; mono sample count
    cmp edx, MP4_PCM_BUF_SIZE / 4
    jbe .ms_ok
    mov edx, MP4_PCM_BUF_SIZE / 4
.ms_ok:
    xor ecx, ecx
.ms_l:
    cmp ecx, edx
    jae .got_frames
    movzx eax, word [rsi + rcx*2]
    mov [r12 + rcx*4], ax
    mov [r12 + rcx*4 + 2], ax
    inc ecx
    jmp .ms_l
.got_frames:
    mov r13d, edx
    jmp .after_dec

.call_dec:
    mov edi, [rbx + MS_AUDIO_FOURCC]
    mov rcx, r12
    mov r8d, MP4_PCM_BUF_SIZE / 4
    call audio_dec_mp4_chunk
    test eax, eax
    jle .ret0
    mov r13d, eax

.after_dec:
    add [rbx + MS_AUDIO_PLAYED], r13d
    cmp dword [rbx + MS_MUTED], 0
    jne .done_fr
    mov rdi, r12
    mov esi, r13d
    call audio_dec_push_alsa
.done_fr:
    mov eax, r13d
    pop r13
    pop r12
    pop rbx
    ret
.ret0:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; mp4_decode(rdi=data, rsi=len, rdx=img_asset_ptr, ecx=slot_idx) -> rax (0/-1)
; Demuxes MP4/MOV container, initializes H.264 decoder, decodes poster frame 0
; into img_asset_ptr, and registers track state in slot_idx (0..3).
; ============================================================================
mp4_decode:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, TP_SIZE + 56
    ; Stack layout:
    ; [rsp + 0 .. 159] = TrakParse struct
    ; [rsp + 160] = img_asset_ptr
    ; [rsp + 168] = slot_idx (d)
    ; [rsp + 172] = has_ftyp (d)
    ; [rsp + 176] = has_video (d)
    ; [rsp + 184] = moov_ptr (q)
    ; [rsp + 192] = moov_end (q)

    test rdi, rdi
    jz .fail
    test rdx, rdx
    jz .fail
    cmp rsi, 24
    jb .fail
    cmp rsi, 0x10000000         ; 256 MB cap
    ja .fail

    ; Normalize slot_idx: <0 -> 0, >=4 -> error
    test ecx, ecx
    jns .sl_chk
    xor ecx, ecx
.sl_chk:
    cmp ecx, MP4_MAX_SLOTS
    jae .fail

    mov [rsp + 160], rdx
    mov [rsp + 168], ecx
    mov dword [rsp + 172], 0
    mov dword [rsp + 176], 0
    mov qword [rsp + 184], 0

    ; Locate slot struct & free previous contents
    mov eax, ecx
    shl rax, 8
    lea rbx, [rel g_mp4_slots]
    add rbx, rax
    push rdi
    push rsi
    mov rdi, rbx
    call mp4_free_slot
    pop rsi
    pop rdi

    ; Allocate persistent copy of MP4 data inside slot
    mov r12, rsi                ; data_len
    lea rax, [r12 + 4095]
    and rax, ~4095
    mov [rbx + MS_DATA_ALLOC], rax
    mov [rbx + MS_DATA_LEN], r12
    push rdi
    mov rdi, rax
    call mem_alloc_pages
    pop rsi                     ; original data ptr
    test rax, rax
    jz .fail_free
    mov [rbx + MS_DATA_PTR], rax
    mov rdi, rax
    mov rdx, r12
    call mem_copy

    ; Scan top-level boxes for ftyp and moov
    mov r12, [rbx + MS_DATA_PTR]
    mov r13, r12
    add r13, [rbx + MS_DATA_LEN]
.top_loop:
    cmp r12, r13
    jae .top_done
    mov rdi, r12
    mov rsi, r13
    call mp4_read_box
    test rax, rax
    jz .top_done
    cmp ecx, FCC_FTYP
    je .got_ftyp
    cmp ecx, FCC_MOOV
    je .got_moov
    jmp .top_next
.got_ftyp:
    mov dword [rsp + 172], 1
    jmp .top_next
.got_moov:
    lea r8, [r12 + rax]
    lea r9, [r12 + rdx]
    mov [rsp + 184], r8
    mov [rsp + 192], r9
.top_next:
    add r12, rdx
    jmp .top_loop

.top_done:
    cmp dword [rsp + 172], 0
    je .fail_free
    mov r12, [rsp + 184]
    test r12, r12
    jz .fail_free
    mov r13, [rsp + 192]

    ; Iterate moov children for trak boxes
.moov_loop:
    cmp r12, r13
    jae .moov_done
    mov rdi, r12
    mov rsi, r13
    call mp4_read_box
    test rax, rax
    jz .moov_done
    mov r14, rdx                ; box_size
    cmp ecx, FCC_TRAK
    jne .moov_next

    ; Zero TrakParse on stack
    mov rdi, rsp
    mov esi, TP_SIZE
    push rax
    call mem_zero
    pop rax

    ; Scan trak children for mdia
    lea r15, [r12 + rax]
    lea r8, [r12 + r14]
.trak_loop:
    cmp r15, r8
    jae .trak_commit
    push r8
    mov rdi, r15
    mov rsi, r8
    call mp4_read_box
    pop r8
    test rax, rax
    jz .trak_commit
    cmp ecx, FCC_MDIA
    jne .trak_next
    push r8
    push rdx
    mov rdi, rsp
    add rdi, 16                 ; TrakParse ptr
    lea rsi, [r15 + rax]
    lea rdx, [r15 + rdx]
    call mp4_parse_mdia
    pop rdx
    pop r8
.trak_next:
    add r15, rdx
    jmp .trak_loop

.trak_commit:
    mov eax, [rsp + TP_HANDLER]
    cmp eax, FCC_VIDE
    je .commit_vid
    cmp eax, FCC_SOUN
    je .commit_aud
    jmp .moov_next

.commit_vid:
    cmp dword [rsp + 176], 0
    jne .moov_next              ; already have primary video track
    mov rdi, rbx
    mov rsi, rsp
    call mp4_build_video_track
    test rax, rax
    jnz .moov_next
    mov dword [rsp + 176], 1
    jmp .moov_next

.commit_aud:
    cmp dword [rbx + MS_HAS_AUDIO], 0
    jne .moov_next
    mov rdi, rbx
    mov rsi, rsp
    call mp4_build_audio_track

.moov_next:
    add r12, r14
    jmp .moov_loop

.moov_done:
    cmp dword [rsp + 176], 0
    je .fail_free

    ; Initialize H.264 decoder with avcC
    mov rdi, [rbx + MS_AVCC_PTR]
    mov esi, [rbx + MS_AVCC_LEN]
    call h264_init_avcc
    test rax, rax
    jnz .fail_free
    mov eax, [rsp + 168]
    mov [rel g_mp4_cur_h264], eax

    ; Update exact cropped dimensions from SPS
    lea rdi, [rbx + MS_WIDTH]
    lea rsi, [rbx + MS_HEIGHT]
    call h264_get_dims

    mov r14d, [rbx + MS_WIDTH]
    mov r15d, [rbx + MS_HEIGHT]
    test r14d, r14d
    jle .fail_free
    test r15d, r15d
    jle .fail_free

    ; Allocate or reuse IMG_PIXELS in img_asset_ptr
    mov r12, [rsp + 160]
    cmp dword [r12 + IMG_VALID], 2
    jne .alloc_pix
    mov rax, [r12 + IMG_PIXELS]
    test rax, rax
    jz .alloc_pix
    cmp [r12 + IMG_WIDTH], r14d
    jne .alloc_pix
    cmp [r12 + IMG_HEIGHT], r15d
    jne .alloc_pix
    mov dword [r12 + IMG_VALID], 1
    jmp .have_pix

.alloc_pix:
    mov eax, r14d
    imul rax, r15
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    push rax
    mov rdi, rax
    call mem_alloc_pages
    pop rcx
    test rax, rax
    jz .fail_free
    mov [r12 + IMG_PIXELS], rax
    mov [r12 + IMG_ALLOC_SIZE], rcx
    mov [r12 + IMG_WIDTH], r14d
    mov [r12 + IMG_HEIGHT], r15d
    mov dword [r12 + IMG_VALID], 1

.have_pix:
    mov [rbx + MS_IMG_PIXELS], rax
    mov [rbx + MS_IMG_ASSET], r12

    ; Decode poster frame (sample 0) immediately!
    mov rdi, rbx
    mov esi, [rsp + 168]
    xor edx, edx
    mov rcx, rax
    call mp4_decode_sample
    test rax, rax
    jnz .fail_free

    ; Mark slot active & playing
    mov dword [rbx + MS_ACTIVE], 1
    mov dword [rbx + MS_PLAYING], 1
    mov dword [rbx + MS_MUTED], 0
    mov dword [rbx + MS_ENDED], 0
    mov dword [rbx + MS_CUR_MS], 0
    mov dword [rbx + MS_FRAME_IDX], 0
    mov dword [rbx + MS_ACHUNK_IDX], 0
    mov dword [rbx + MS_AUDIO_PLAYED], 0
    mov qword [rbx + MS_LAST_TICK_US], 0

    xor eax, eax
    jmp .epilogue

.fail_free:
    mov rdi, rbx
    call mp4_free_slot
.fail:
    mov rax, -1
.epilogue:
    add rsp, TP_SIZE + 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; mp4_tick_videos(rdi=doc_ptr) -> rax (1 if any active video advanced a frame)
; Advances playback clocks via sys_now_us (CLOCK_MONOTONIC), decodes next video
; frame(s) into IMG_PIXELS, and pushes PTS-synced audio chunks to ALSA.
; ============================================================================
mp4_tick_videos:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp+0]=now_us, [rsp+8]=any_changed, [rsp+12]=slot_idx

    call sys_now_us
    mov [rsp + 0], rax
    mov dword [rsp + 8], 0
    mov dword [rsp + 12], 0
    lea rbx, [rel g_mp4_slots]

.slot_loop:
    mov r12d, [rsp + 12]
    cmp r12d, MP4_MAX_SLOTS
    jae .done
    cmp dword [rbx + MS_ACTIVE], 0
    je .slot_next
    cmp dword [rbx + MS_PLAYING], 0
    je .slot_next
    cmp dword [rbx + MS_ENDED], 0
    jne .slot_next
    cmp dword [rbx + MS_FRAME_CNT], 2
    jl .slot_next

    mov rax, [rbx + MS_LAST_TICK_US]
    test rax, rax
    jnz .calc_dt
    mov rax, [rsp + 0]
    mov [rbx + MS_LAST_TICK_US], rax
    jmp .slot_next

.calc_dt:
    mov rcx, [rsp + 0]
    sub rcx, rax                ; dt_us
    cmp rcx, 1000
    jl .slot_next
    ; elapsed_ms = dt_us / 1000
    mov rax, rcx
    xor edx, edx
    mov r8d, 1000
    div r8
    ; Cap catch-up dt at 250 ms per tick so UI pauses don't burst
    cmp rax, 250
    jbe .dt_ok
    mov eax, 250
.dt_ok:
    add [rbx + MS_CUR_MS], eax
    mov rax, [rsp + 0]
    mov [rbx + MS_LAST_TICK_US], rax

    ; Find target video frame whose pts_ms <= cur_ms (cap catch-up at 8 frames)
    mov r13d, [rbx + MS_CUR_MS]
    mov r14d, [rbx + MS_FRAME_IDX]
    mov r8, [rbx + MS_VSAMPS_PTR]
    mov r15d, r14d              ; target_idx
    xor ecx, ecx                ; steps
.find_tgt:
    cmp ecx, 8
    jae .check_adv
    lea eax, [r15d + 1]
    cmp eax, [rbx + MS_FRAME_CNT]
    jae .check_adv
    imul rdx, rax, VS_STRIDE
    cmp [r8 + rdx + VS_PTS_MS], r13d
    ja .check_adv
    mov r15d, eax
    inc ecx
    jmp .find_tgt

.check_adv:
    cmp r15d, r14d
    jle .chk_audio
    ; Decode intermediate frames (out_bgra = NULL) then final target_idx with BGRA!
.dec_step:
    inc r14d
    xor rcx, rcx
    cmp r14d, r15d
    jne .dec_go
    mov rcx, [rbx + MS_IMG_PIXELS]
.dec_go:
    mov rdi, rbx
    mov esi, r12d
    mov edx, r14d
    call mp4_decode_sample
    cmp r14d, r15d
    jl .dec_step

    mov [rbx + MS_FRAME_IDX], r15d
    mov dword [rsp + 8], 1

.chk_audio:
    ; Push any audio chunks whose pts_ms <= cur_ms
    cmp dword [rbx + MS_HAS_AUDIO], 0
    je .chk_end
    mov r8, [rbx + MS_ACHUNKS_PTR]
.aud_loop:
    mov esi, [rbx + MS_ACHUNK_IDX]
    cmp esi, [rbx + MS_ACHUNK_CNT]
    jae .chk_end
    imul rax, rsi, AC_STRIDE
    cmp [r8 + rax + AC_PTS_MS], r13d
    ja .chk_end
    push r8
    mov rdi, rbx
    call mp4_push_audio_chunk
    pop r8
    inc dword [rbx + MS_ACHUNK_IDX]
    jmp .aud_loop

.chk_end:
    mov eax, [rbx + MS_FRAME_IDX]
    inc eax
    cmp eax, [rbx + MS_FRAME_CNT]
    jb .slot_next
    mov eax, [rbx + MS_DUR_MS]
    cmp [rbx + MS_CUR_MS], eax
    jb .slot_next
    mov [rbx + MS_CUR_MS], eax
    mov dword [rbx + MS_ENDED], 1
    mov dword [rbx + MS_PLAYING], 0

.slot_next:
    add rbx, MS_SIZE
    inc dword [rsp + 12]
    jmp .slot_loop

.done:
    mov eax, [rsp + 8]
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; mp4_video_control(edi=slot_idx, esi=cmd, edx=arg) -> rax (0 ok, -1 err)
;   cmd=0: toggle play/pause
;   cmd=1: play
;   cmd=2: pause
;   cmd=3: seek (arg = target_ms -> nearest preceding stss keyframe + decode forward)
;   cmd=4: toggle mute
;   cmd=5: set mute (arg = 0/1)
; ============================================================================
mp4_video_control:
    cmp edi, MP4_MAX_SLOTS
    jae .err
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12d, edi               ; slot_idx
    mov eax, edi
    shl rax, 8
    lea rbx, [rel g_mp4_slots]
    add rbx, rax
    cmp dword [rbx + MS_ACTIVE], 0
    je .fail

    cmp esi, 0
    je .cmd_toggle
    cmp esi, 1
    je .cmd_play
    cmp esi, 2
    je .cmd_pause
    cmp esi, 3
    je .cmd_seek
    cmp esi, 4
    je .cmd_tmute
    cmp esi, 5
    je .cmd_smute
    jmp .fail

.cmd_toggle:
    xor dword [rbx + MS_PLAYING], 1
    mov qword [rbx + MS_LAST_TICK_US], 0
    cmp dword [rbx + MS_PLAYING], 0
    je .ok
    cmp dword [rbx + MS_ENDED], 0
    je .ok
    xor edx, edx
    jmp .do_seek_resume

.cmd_play:
    mov dword [rbx + MS_PLAYING], 1
    mov qword [rbx + MS_LAST_TICK_US], 0
    cmp dword [rbx + MS_ENDED], 0
    je .ok
    xor edx, edx
    jmp .do_seek_resume

.cmd_pause:
    mov dword [rbx + MS_PLAYING], 0
    mov qword [rbx + MS_LAST_TICK_US], 0
    jmp .ok

.cmd_tmute:
    xor dword [rbx + MS_MUTED], 1
    jmp .ok

.cmd_smute:
    xor eax, eax
    test edx, edx
    setnz al
    mov [rbx + MS_MUTED], eax
    jmp .ok

.cmd_seek:
.do_seek_resume:
    ; Clamp target_ms (edx) to [0, dur_ms]
    test edx, edx
    jns .sk_hi
    xor edx, edx
.sk_hi:
    cmp edx, [rbx + MS_DUR_MS]
    jle .sk_ok
    mov edx, [rbx + MS_DUR_MS]
.sk_ok:
    mov r13d, edx               ; target_ms

    ; Find target_idx: largest i with vsamp[i].pts_ms <= target_ms
    mov r8, [rbx + MS_VSAMPS_PTR]
    mov r9d, [rbx + MS_FRAME_CNT]
    xor r14d, r14d              ; target_idx = 0
    xor ecx, ecx
.find_t:
    cmp ecx, r9d
    jae .find_kf
    imul rax, rcx, VS_STRIDE
    cmp [r8 + rax + VS_PTS_MS], r13d
    ja .find_kf
    mov r14d, ecx
    inc ecx
    jmp .find_t

.find_kf:
    ; Find nearest preceding keyframe kf_idx <= target_idx
    mov r15d, r14d
.kf_back:
    test r15d, r15d
    jz .kf_found
    imul rax, r15, VS_STRIDE
    cmp dword [r8 + rax + VS_IS_KF], 0
    jne .kf_found
    dec r15d
    jmp .kf_back

.kf_found:
    ; Re-init H.264 DPB cleanly from avcC
    mov rdi, [rbx + MS_AVCC_PTR]
    mov esi, [rbx + MS_AVCC_LEN]
    call h264_init_avcc
    test rax, rax
    jnz .fail
    mov [rel g_mp4_cur_h264], r12d

    ; Decode from kf_idx forward to target_idx (BGRA only on target_idx!)
.sk_dec:
    xor rcx, rcx
    cmp r15d, r14d
    jne .sk_go
    mov rcx, [rbx + MS_IMG_PIXELS]
.sk_go:
    mov rdi, rbx
    mov esi, r12d
    mov edx, r15d
    call mp4_decode_sample
    test rax, rax
    jnz .fail
    cmp r15d, r14d
    jae .sk_done
    inc r15d
    jmp .sk_dec

.sk_done:
    mov [rbx + MS_FRAME_IDX], r14d
    mov [rbx + MS_CUR_MS], r13d
    mov dword [rbx + MS_ENDED], 0
    mov qword [rbx + MS_LAST_TICK_US], 0

    ; Reposition audio chunk cursor to target_ms
    cmp dword [rbx + MS_HAS_AUDIO], 0
    je .ok
    mov r8, [rbx + MS_ACHUNKS_PTR]
    mov r9d, [rbx + MS_ACHUNK_CNT]
    xor ecx, ecx
.sk_aud:
    cmp ecx, r9d
    jae .sk_aud_set
    imul rax, rcx, AC_STRIDE
    cmp [r8 + rax + AC_PTS_MS], r13d
    jae .sk_aud_set
    inc ecx
    jmp .sk_aud
.sk_aud_set:
    mov [rbx + MS_ACHUNK_IDX], ecx

.ok:
    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err:
    mov rax, -1
    ret

; ============================================================================
; mp4_video_get_state(edi=slot_idx, rsi=out_state_64b) -> rax (0 ok, -1 err)
; Fills 64-byte state struct:
;   [0]=playing, [4]=muted, [8]=ended, [12]=cur_ms, [16]=dur_ms,
;   [20]=width, [24]=height, [28]=frame_idx, [32]=frame_count,
;   [36]=has_audio, [40]=audio_frames_played
; ============================================================================
mp4_video_get_state:
    cmp edi, MP4_MAX_SLOTS
    jae .err
    test rsi, rsi
    jz .err
    push rbx
    push r12
    mov r12, rsi
    mov eax, edi
    shl rax, 8
    lea rbx, [rel g_mp4_slots]
    add rbx, rax
    cmp dword [rbx + MS_ACTIVE], 0
    je .fail

    mov rdi, r12
    mov esi, 64
    call mem_zero

    mov eax, [rbx + MS_PLAYING]
    mov [r12 + 0], eax
    mov eax, [rbx + MS_MUTED]
    mov [r12 + 4], eax
    mov eax, [rbx + MS_ENDED]
    mov [r12 + 8], eax
    mov eax, [rbx + MS_CUR_MS]
    mov [r12 + 12], eax
    mov eax, [rbx + MS_DUR_MS]
    mov [r12 + 16], eax
    mov eax, [rbx + MS_WIDTH]
    mov [r12 + 20], eax
    mov eax, [rbx + MS_HEIGHT]
    mov [r12 + 24], eax
    mov eax, [rbx + MS_FRAME_IDX]
    mov [r12 + 28], eax
    mov eax, [rbx + MS_FRAME_CNT]
    mov [r12 + 32], eax
    mov eax, [rbx + MS_HAS_AUDIO]
    mov [r12 + 36], eax
    mov eax, [rbx + MS_AUDIO_PLAYED]
    mov [r12 + 40], eax

    xor eax, eax
    pop r12
    pop rbx
    ret
.fail:
    pop r12
    pop rbx
.err:
    mov rax, -1
    ret
