#!/usr/bin/env python3
"""
Assemblium v0.8.0 Native Built-In PDF Viewer Test Suite (P8-6)
Tests src/render/pdf_view.asm:
  - pdf_view.o section size budget (.text + .rodata <= 45 KB) & exported symbols
  - Assemblium-exported PDF (--headless --pdf)
  - Real multi-page PDF with FlateDecode streams, styled text (bold/mono/escapes/hex/TJ),
    colored vector shapes/curves/triangles (nonzero & even-odd fills + stroke + clip),
    and embedded DCTDecode JPEG + FlateDecode RGB images
  - PDF 1.5+ compressed /XRef stream with FlateDecode + PNG Up predictor (/Predictor 12)
  - Damaged xref linear fallback scan
  - Page navigation (click & keyboard), zoom (75% / 100% / 125%), dark toolbar, and color buckets
"""

import io
import os
import re
import struct
import subprocess
import sys
import zlib
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD_DIR = os.path.join(ROOT, "build", "test_pdf_view")
PDF_VIEW_SRC = os.path.join(ROOT, "src", "render", "pdf_view.asm")
PDF_VIEW_OBJ = os.path.join(BUILD_DIR, "pdf_view.o")
DRIVER_ASM = os.path.join(BUILD_DIR, "driver.asm")
DRIVER_OBJ = os.path.join(BUILD_DIR, "driver.o")
DRIVER_BIN = os.path.join(BUILD_DIR, "pdf_view_driver")
ASSEMBLIUM_BIN = os.path.join(ROOT, "assemblium")

SIZE_BUDGET_BYTES = 45 * 1024

REQUIRED_SYMBOLS = [
    "pdf_view_is_pdf",
    "pdf_view_load",
    "pdf_view_render_page",
    "pdf_view_handle_click",
    "pdf_view_handle_key",
    "pdf_view_get_info",
    "pdf_view_close",
    "pdf_view_paint_toolbar",
]

DRIVER_SOURCE = r"""; Pure x86-64 NASM test driver for src/render/pdf_view.asm
%include "syscall.inc"
%include "abi.inc"

extern sys_openat, sys_fstat, sys_read_full, sys_write_all, sys_close, sys_exit_group
extern mem_alloc_pages, mem_free_pages, mem_copy
extern str_len, print_cstr, print_u64
extern ttf_init
extern fb_init, fb_free, fb_clear
extern png_encode
extern pdf_view_is_pdf, pdf_view_load, pdf_view_render_page
extern pdf_view_handle_click, pdf_view_handle_key, pdf_view_get_info, pdf_view_close

section .rodata
s_bad_html:     db "<html><body>Not a PDF</body></html>", 0
s_bad_title:    db "bad.html", 0
s_title:        db "test_doc.pdf", 0
s_sp:           db " ", 0
s_nl:           db 10, 0
s_tag_p0_100:   db "P0_100 ", 0
s_tag_p0_75:    db "P0_75 ", 0
s_tag_p0_125:   db "P0_125 ", 0
s_tag_p1_100:   db "P1_100 ", 0
s_tag_nav:      db "NAV_OK ", 0
s_tag_closed:   db "CLOSED ", 0
s_f_p0_100:     db "/page0_100.png", 0
s_f_p0_75:      db "/page0_75.png", 0
s_f_p0_125:     db "/page0_125.png", 0
s_f_p1_100:     db "/page1_100.png", 0
s_err_msg:      db "DRIVER_FAIL", 10, 0

section .bss
align 8
g_fb:           resb FB_SIZE
g_stat:         resb STAT_SIZE
g_info:         resd 8
g_path_buf:     resb 512

section .text
global _start

; helper: save_png(rdi=dir_cstr, rsi=suffix_cstr)
save_png:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 40
    mov r12, rdi
    mov r13, rsi

    ; Build path in g_path_buf
    mov rdi, r12
    call str_len
    mov rbx, rax
    lea rdi, [rel g_path_buf]
    mov rsi, r12
    mov rdx, rbx
    call mem_copy
    mov rdi, r13
    call str_len
    lea rdi, [rel g_path_buf]
    add rdi, rbx
    mov rsi, r13
    lea rdx, [rax + 1]
    call mem_copy

    ; Encode framebuffer to PNG
    lea rbx, [rel g_fb]
    mov rdi, [rbx + FB_PIXELS]
    mov esi, [rbx + FB_WIDTH]
    mov edx, [rbx + FB_HEIGHT]
    mov ecx, [rbx + FB_STRIDE]
    lea r8, [rsp + 0]           ; &out_buf
    lea r9, [rsp + 8]           ; &out_len
    lea rax, [rsp + 16]         ; &out_cap
    sub rsp, 16
    mov [rsp + 0], rax
    call png_encode
    add rsp, 16
    test rax, rax
    jnz .done

    ; Write PNG file
    mov edi, AT_FDCWD
    lea rsi, [rel g_path_buf]
    mov edx, O_WRONLY | O_CREAT | O_TRUNC
    mov ecx, 0644o
    call sys_openat
    test rax, rax
    js .free_png
    mov r12, rax                ; fd
    mov rdi, r12
    mov rsi, [rsp + 0]
    mov rdx, [rsp + 8]
    call sys_write_all
    mov rdi, r12
    call sys_close

.free_png:
    mov rdi, [rsp + 0]
    mov rsi, [rsp + 16]
    call mem_free_pages
.done:
    add rsp, 40
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; helper: print_info(rdi=tag_cstr, esi=content_h)
print_info:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi
    mov r12d, esi
    lea rdi, [rel g_info]
    call pdf_view_get_info

    mov edi, STDOUT_FD
    mov rsi, rbx
    call print_cstr

    xor ebx, ebx
.lp:
    cmp ebx, 8
    jge .ch
    lea rax, [rel g_info]
    mov edi, STDOUT_FD
    mov esi, [rax + rbx * 4]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel s_sp]
    call print_cstr
    inc ebx
    jmp .lp
.ch:
    mov edi, STDOUT_FD
    mov esi, r12d
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel s_nl]
    call print_cstr
    add rsp, 8
    pop r12
    pop rbx
    ret

_start:
    mov r12, [rsp]              ; argc
    cmp r12, 3
    jl .fail
    mov r13, [rsp + 16]         ; argv[1] = pdf_path
    mov r14, [rsp + 24]         ; argv[2] = out_dir

    ; Self-test negative cases for pdf_view_is_pdf & pdf_view_load
    xor edi, edi
    xor esi, esi
    call pdf_view_is_pdf
    test eax, eax
    jnz .fail

    lea rdi, [rel s_bad_html]
    mov esi, 35
    call pdf_view_is_pdf
    test eax, eax
    jnz .fail

    lea rdi, [rel s_bad_html]
    mov esi, 35
    lea rdx, [rel s_bad_title]
    mov ecx, 8
    call pdf_view_load
    cmp eax, -1
    jne .fail

    ; Init TrueType & 1280x800 framebuffer
    xor edi, edi
    call ttf_init
    lea rdi, [rel g_fb]
    mov esi, 1280
    mov edx, 800
    call fb_init
    test rax, rax
    jnz .fail

    ; Open and read input PDF
    mov edi, AT_FDCWD
    mov rsi, r13
    mov edx, O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .fail
    mov r15, rax                ; fd

    mov rdi, r15
    lea rsi, [rel g_stat]
    call sys_fstat
    test rax, rax
    js .fail
    mov rbx, [rel g_stat + STAT_ST_SIZE]
    test rbx, rbx
    jle .fail

    lea rdi, [rbx + 4096]
    and rdi, ~4095
    push rdi                    ; file_cap
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov rbp, rax                ; file_buf

    mov rdi, r15
    mov rsi, rbp
    mov rdx, rbx
    call sys_read_full
    mov rdi, r15
    call sys_close

    ; Verify pdf_view_is_pdf == 1
    mov rdi, rbp
    mov rsi, rbx
    call pdf_view_is_pdf
    cmp eax, 1
    jne .fail

    ; Load PDF
    mov rdi, rbp
    mov rsi, rbx
    lea rdx, [rel s_title]
    mov ecx, 12
    call pdf_view_load
    test eax, eax
    jnz .fail

    ; Free input file buffer right away to prove pdf_view owns its copy!
    pop rsi                     ; file_cap
    mov rdi, rbp
    call mem_free_pages

    ; 1) Render Page 0 at 100% zoom (vp_y0=74, vp_h=700, scroll_y=0)
    lea rdi, [rel g_fb]
    mov esi, 0xFF0D1117
    call fb_clear
    lea rdi, [rel g_fb]
    mov esi, 74
    mov edx, 700
    xor ecx, ecx
    call pdf_view_render_page
    mov esi, eax
    lea rdi, [rel s_tag_p0_100]
    call print_info
    mov rdi, r14
    lea rsi, [rel s_f_p0_100]
    call save_png

    ; 2) Click Zoom '-' button (x = 1280 - 112 = 1168, y = 74 + 18 = 92) -> 75%
    mov edi, 1168
    mov esi, 92
    mov edx, 74
    mov ecx, 1280
    call pdf_view_handle_click
    cmp eax, 1
    jne .fail
    lea rdi, [rel g_fb]
    mov esi, 74
    mov edx, 700
    xor ecx, ecx
    call pdf_view_render_page
    mov esi, eax
    lea rdi, [rel s_tag_p0_75]
    call print_info
    mov rdi, r14
    lea rsi, [rel s_f_p0_75]
    call save_png

    ; 3) Press '+' twice -> 100% -> 125%
    mov edi, '+'
    call pdf_view_handle_key
    cmp eax, 1
    jne .fail
    mov edi, '+'
    call pdf_view_handle_key
    cmp eax, 1
    jne .fail
    lea rdi, [rel g_fb]
    mov esi, 74
    mov edx, 700
    xor ecx, ecx
    call pdf_view_render_page
    mov esi, eax
    lea rdi, [rel s_tag_p0_125]
    call print_info
    mov rdi, r14
    lea rsi, [rel s_f_p0_125]
    call save_png

    ; 4) Reset zoom to 100% with '0'
    mov edi, '0'
    call pdf_view_handle_key
    cmp eax, 1
    jne .fail

    ; 5) If multi-page (page_count >= 2), test navigation & render Page 1
    lea rdi, [rel g_info]
    call pdf_view_get_info
    cmp dword [rel g_info + 8], 2
    jl .close_up

    ; Click 'Next >' button (cx=640, x=640+80=720, y=92)
    mov edi, 720
    mov esi, 92
    mov edx, 74
    mov ecx, 1280
    call pdf_view_handle_click
    cmp eax, 1
    jne .fail
    lea rdi, [rel g_fb]
    mov esi, 74
    mov edx, 700
    xor ecx, ecx
    call pdf_view_render_page
    mov esi, eax
    lea rdi, [rel s_tag_p1_100]
    call print_info
    mov rdi, r14
    lea rsi, [rel s_f_p1_100]
    call save_png

    ; Test keyboard Left -> page 0, PgDn -> page 1, Click '< Prev' -> page 0
    mov edi, UIKEY_LEFT
    call pdf_view_handle_key
    cmp eax, 1
    jne .fail
    mov edi, UIKEY_PGDN
    call pdf_view_handle_key
    cmp eax, 1
    jne .fail
    mov edi, 560                ; cx - 80 (< Prev)
    mov esi, 92
    mov edx, 74
    mov ecx, 1280
    call pdf_view_handle_click
    cmp eax, 1
    jne .fail
    lea rdi, [rel s_tag_nav]
    xor esi, esi
    call print_info

.close_up:
    call pdf_view_close
    lea rdi, [rel s_tag_closed]
    xor esi, esi
    call print_info

    lea rdi, [rel g_fb]
    call fb_free
    xor edi, edi
    call sys_exit_group

.fail:
    mov edi, STDERR_FD
    lea rsi, [rel s_err_msg]
    call print_cstr
    mov edi, 1
    call sys_exit_group
"""


def run_cmd(cmd, cwd=ROOT):
    res = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        raise RuntimeError(
            f"Command failed ({res.returncode}): {' '.join(cmd)}\n"
            f"STDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"
        )
    return res


def assemble_and_check_budget():
    os.makedirs(BUILD_DIR, exist_ok=True)
    run_cmd(["nasm", "-f", "elf64", "-Iinclude/", PDF_VIEW_SRC, "-o", PDF_VIEW_OBJ])

    # Check exact .text + .rodata size via readelf -S
    res = run_cmd(["readelf", "-S", "-W", PDF_VIEW_OBJ])
    text_sz = 0
    rodata_sz = 0
    bss_sz = 0
    for line in res.stdout.splitlines():
        m = re.search(r"\[\s*\d+\]\s+(\.\S+)\s+\S+\s+[0-9a-f]+\s+[0-9a-f]+\s+([0-9a-f]+)", line)
        if not m:
            continue
        name, sz_hex = m.group(1), m.group(2)
        sz = int(sz_hex, 16)
        if name == ".text":
            text_sz = sz
        elif name == ".rodata":
            rodata_sz = sz
        elif name == ".bss":
            bss_sz = sz

    total = text_sz + rodata_sz
    assert text_sz > 0, "Empty .text section!"
    assert total <= SIZE_BUDGET_BYTES, (
        f"pdf_view.o .text + .rodata = {total} B exceeds budget {SIZE_BUDGET_BYTES} B!"
    )

    # Check exported symbols
    nm_res = run_cmd(["nm", "-g", "--defined-only", PDF_VIEW_OBJ])
    syms = set()
    for line in nm_res.stdout.splitlines():
        parts = line.split()
        if len(parts) >= 3:
            syms.add(parts[2])
    for req in REQUIRED_SYMBOLS:
        assert req in syms, f"Missing required exported symbol: {req}"

    print(
        f"[PASS] pdf_view.o size budget: .text={text_sz} B, .rodata={rodata_sz} B, "
        f"total={total} B ({total/1024:.2f} KB <= 45.00 KB), .bss={bss_sz} B"
    )
    print(f"[PASS] Exported symbols verified: {sorted(syms)}")
    return text_sz, rodata_sz, sorted(syms)


def build_driver():
    with open(DRIVER_ASM, "w") as f:
        f.write(DRIVER_SOURCE)
    run_cmd(["nasm", "-f", "elf64", "-Iinclude/", DRIVER_ASM, "-o", DRIVER_OBJ])

    link_objs = [
        DRIVER_OBJ,
        PDF_VIEW_OBJ,
        os.path.join(ROOT, "build/rel/mem.o"),
        os.path.join(ROOT, "build/rel/util.o"),
        os.path.join(ROOT, "build/rel/sys.o"),
        os.path.join(ROOT, "build/rel/net/inflate.o"),
        os.path.join(ROOT, "build/rel/render/jpeg.o"),
        os.path.join(ROOT, "build/rel/render/png.o"),
        os.path.join(ROOT, "build/rel/render/font.o"),
        os.path.join(ROOT, "build/rel/render/ttf.o"),
        os.path.join(ROOT, "build/rel/render/fb.o"),
    ]
    for obj in link_objs:
        assert os.path.exists(obj), f"Missing object file: {obj}"

    run_cmd([
        "ld", "--nostdlib", "-static", "-z", "noexecstack",
        "-o", DRIVER_BIN, *link_objs
    ])
    print(f"[PASS] Linked standalone pure-ASM test driver: {DRIVER_BIN}")


def parse_driver_output(stdout):
    parsed = {}
    for line in stdout.strip().splitlines():
        parts = line.strip().split()
        if len(parts) == 10:
            tag = parts[0]
            nums = [int(x) for x in parts[1:]]
            parsed[tag] = {
                "active": nums[0],
                "cur_page": nums[1],
                "page_count": nums[2],
                "zoom_pct": nums[3],
                "page_w_pt": nums[4],
                "page_h_pt": nums[5],
                "drawn_ops": nums[6],
                "drawn_imgs": nums[7],
                "content_h": nums[8],
            }
    return parsed


def make_test_jpeg_bytes(w=96, h=64):
    """Generate a real colorful baseline JPEG (SOF0) in memory."""
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            if x < w // 3:
                px[x, y] = (230, 50, 60)      # crimson
            elif x < (2 * w) // 3:
                px[x, y] = (40, 185, 95)      # emerald
            else:
                px[x, y] = (45, 120, 235)     # royal blue
            if (x - w // 2) ** 2 + (y - h // 2) ** 2 < 220:
                px[x, y] = (250, 210, 40)     # golden center circle
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=92, progressive=False, subsampling=0)
    return buf.getvalue()


def make_flate_rgb_bytes(w=48, h=48):
    """Generate FlateDecode-compressed RGB image data (gradient + magenta/cyan stripes)."""
    raw = bytearray()
    for y in range(h):
        for x in range(w):
            if (x // 8 + y // 8) % 2 == 0:
                raw.extend((210, 40, 180))    # magenta
            else:
                raw.extend((20, 195, 215))    # cyan
    return zlib.compress(bytes(raw))


def build_classic_pdf(objects_dict, root_obj=1):
    """Build a standards-compliant PDF 1.4 file with exact 20-byte xref table."""
    out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    max_id = max(objects_dict.keys())
    offsets = {}
    for obj_id in sorted(objects_dict.keys()):
        offsets[obj_id] = len(out)
        out.extend(f"{obj_id} 0 obj\n".encode("ascii"))
        out.extend(objects_dict[obj_id])
        out.extend(b"\nendobj\n")

    xref_off = len(out)
    out.extend(f"xref\n0 {max_id + 1}\n".encode("ascii"))
    out.extend(b"0000000000 65535 f \n")
    for obj_id in range(1, max_id + 1):
        if obj_id in offsets:
            out.extend(f"{offsets[obj_id]:010d} 00000 n \n".encode("ascii"))
        else:
            out.extend(b"0000000000 65535 f \n")
    out.extend(
        f"trailer\n<< /Size {max_id + 1} /Root {root_obj} 0 R >>\nstartxref\n{xref_off}\n%%EOF\n".encode("ascii")
    )
    return bytes(out)


def build_pdf15_xref_stream(objects_dict, root_obj=1):
    """Build a PDF 1.5 file with compressed /Type /XRef stream + PNG Up predictor (/Predictor 12)."""
    out = bytearray(b"%PDF-1.5\n%\xe2\xe3\xcf\xd3\n")
    max_id = max(objects_dict.keys())
    xref_id = max_id + 1
    offsets = {}
    for obj_id in sorted(objects_dict.keys()):
        offsets[obj_id] = len(out)
        out.extend(f"{obj_id} 0 obj\n".encode("ascii"))
        out.extend(objects_dict[obj_id])
        out.extend(b"\nendobj\n")

    xref_off = len(out)
    offsets[xref_id] = xref_off

    # Build raw xref entries with /W [1 3 1] (5 bytes per row)
    rows = []
    for obj_id in range(0, xref_id + 1):
        if obj_id == 0:
            rows.append(struct.pack(">B", 0) + b"\x00\x00\x00" + b"\xff")
        elif obj_id in offsets:
            off = offsets[obj_id]
            rows.append(
                struct.pack(">B", 1)
                + bytes([(off >> 16) & 0xFF, (off >> 8) & 0xFF, off & 0xFF])
                + b"\x00"
            )
        else:
            rows.append(b"\x00\x00\x00\x00\x00")

    # Apply PNG Up predictor (filter byte = 2)
    encoded = bytearray()
    prev = bytes(5)
    for row in rows:
        encoded.append(2)
        for i in range(5):
            encoded.append((row[i] - prev[i]) & 0xFF)
        prev = row

    comp = zlib.compress(bytes(encoded))
    xref_dict = (
        f"<< /Type /XRef /Size {xref_id + 1} /Root {root_obj} 0 R "
        f"/W [1 3 1] /Filter /FlateDecode "
        f"/DecodeParms << /Predictor 12 /Columns 5 >> "
        f"/Length {len(comp)} >>\nstream\n"
    ).encode("ascii") + comp + b"\nendstream"

    out.extend(f"{xref_id} 0 obj\n".encode("ascii"))
    out.extend(xref_dict)
    out.extend(b"\nendobj\n")
    out.extend(f"startxref\n{xref_off}\n%%EOF\n".encode("ascii"))
    return bytes(out)


def generate_multipage_pdf():
    """Generate a rich 2-page PDF with FlateDecode streams, curves, colors, text & JPEG."""
    jpg_bytes = make_test_jpeg_bytes(96, 64)
    flate_img = make_flate_rgb_bytes(48, 48)

    # Page 1: Navy banner, bold title, mono subtitle, literal/octal/hex/TJ text,
    # colored vectors (triangle, cubic Bezier curve, even-odd star/nested rect),
    # CMYK bar, stroked border, and embedded DCTDecode JPEG!
    p1_stream = (
        b"0.10 0.16 0.32 rg 36 700 540 62 re f\n"
        b"1 1 1 rg\n"
        b"BT /F2 22 Tf 52 724 Td (Assemblium Native PDF Viewer \\(v0.8.0\\)) Tj ET\n"
        b"0.12 0.14 0.18 rg\n"
        b"BT /F3 12 Tf 52 670 Td (Page 1: \\101\\102\\103 FlateDecode + ) Tj <486578537472> Tj ET\n"
        b"BT /F1 13 Tf 1 0 0 1 52 642 Tm [(Kerning ) -80 (TJ ) 40 (Array Render)] TJ ET\n"
        # Crimson filled triangle + dark stroke (B)
        b"0.86 0.18 0.22 rg 0.10 0.10 0.12 RG 2 w\n"
        b"60 510 m 180 510 l 120 610 l h B\n"
        # Emerald cubic Bezier filled blob (c / v / y)
        b"0.14 0.68 0.36 rg\n"
        b"220 515 m 220 605 340 605 340 515 c 340 490 220 490 220 515 c h f\n"
        # CMYK orange banner bar (k)
        b"0 0.45 0.90 0.05 k 380 520 180 70 re f\n"
        # Even-odd hole (f*): outer purple square + inner cutout
        b"0.48 0.22 0.78 rg 60 360 120 110 re 90 390 60 50 re f*\n"
        # Embedded DCTDecode JPEG inside transformed CTM!
        b"q 240 0 0 160 240 310 cm /Im1 Do Q\n"
        # Clipped teal stripe (W n)
        b"q 60 220 200 40 re W n 0.08 0.65 0.72 rg 40 200 300 80 re f Q\n"
    )
    p1_comp = zlib.compress(p1_stream)

    # Page 2: Completely distinct emerald/amber theme, FlateDecode RGB image, different layout!
    p2_stream = (
        b"0.08 0.44 0.28 rg 36 690 540 72 re f\n"
        b"1 0.96 0.80 rg\n"
        b"BT /F2 24 Tf 52 718 Td (Second Page - Distinct Layout!) Tj ET\n"
        b"0.15 0.15 0.18 rg\n"
        b"BT /F1 14 Tf 18 TL 52 650 Td (Line one on Page 2) Tj T* (Line two via T* leading) Tj ' ET\n"
        # Large golden yellow block in upper-middle (very different from Page 1!)
        b"0.96 0.76 0.12 rg 50 420 510 180 re f\n"
        # Stroked diagonal cross
        b"0.75 0.12 0.15 RG 4 w 60 430 m 550 590 l 550 430 m 60 590 l S\n"
        # Embedded FlateDecode RGB image
        b"q 180 0 0 180 210 190 cm /Im2 Do Q\n"
        # Grayscale footer bar (g)
        b"0.25 g 50 100 510 40 re f\n"
    )
    p2_comp = zlib.compress(p2_stream)

    objs = {
        1: b"<< /Type /Catalog /Pages 2 0 R >>",
        2: b"<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 /MediaBox [0 0 612 792] >>",
        3: (
            b"<< /Type /Page /Parent 2 0 R "
            b"/Resources << /Font << /F1 5 0 R /F2 6 0 R /F3 7 0 R >> "
            b"/XObject << /Im1 10 0 R >> >> /Contents 8 0 R >>"
        ),
        4: (
            b"<< /Type /Page /Parent 2 0 R "
            b"/Resources << /Font << /F1 5 0 R /F2 6 0 R /F3 7 0 R >> "
            b"/XObject << /Im2 11 0 R >> >> /Contents 9 0 R >>"
        ),
        5: b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        6: b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>",
        7: b"<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>",
        8: f"<< /Filter /FlateDecode /Length {len(p1_comp)} >>\nstream\n".encode("ascii") + p1_comp + b"\nendstream",
        9: f"<< /Filter /FlateDecode /Length {len(p2_comp)} >>\nstream\n".encode("ascii") + p2_comp + b"\nendstream",
        10: (
            f"<< /Type /XObject /Subtype /Image /Width 96 /Height 64 "
            f"/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode "
            f"/Length {len(jpg_bytes)} >>\nstream\n"
        ).encode("ascii") + jpg_bytes + b"\nendstream",
        11: (
            f"<< /Type /XObject /Subtype /Image /Width 48 /Height 48 "
            f"/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode "
            f"/Length {len(flate_img)} >>\nstream\n"
        ).encode("ascii") + flate_img + b"\nendstream",
    }
    return objs


def count_color_buckets(img, box):
    """Count distinct coarse RGB color buckets (4-bit quantized) inside box."""
    x0, y0, x1, y1 = box
    px = img.load()
    buckets = set()
    for y in range(y0, y1, 2):
        for x in range(x0, x1, 2):
            r, g, b = px[x, y][:3]
            buckets.add((r >> 5, g >> 5, b >> 5))
    return buckets


def verify_toolbar_and_desk(img, vp_y0=74):
    """Verify dark toolbar (#161b22 bg, #30363d bottom border) & dark desk (#21262d)."""
    px = img.load()
    # Toolbar background sample (away from buttons/text)
    tb_col = px[300, vp_y0 + 18][:3]
    assert tb_col == (0x16, 0x1B, 0x22), f"Expected toolbar bg #161b22, got {tb_col}"
    # Toolbar bottom border
    bdr_col = px[300, vp_y0 + 35][:3]
    assert bdr_col == (0x30, 0x36, 0x3D), f"Expected toolbar border #30363d, got {bdr_col}"
    # Dark desk background on left margin
    desk_col = px[20, vp_y0 + 100][:3]
    assert desk_col == (0x21, 0x26, 0x2D), f"Expected dark desk #21262d, got {desk_col}"


def measure_page_sheet_width(img, y_probe=150):
    """Measure horizontal extent of the non-desk white page sheet."""
    w, _ = img.size
    px = img.load()
    xs = [x for x in range(w) if px[x, y_probe][:3] != (0x21, 0x26, 0x2D) and px[x, y_probe][:3][0] > 200]
    if not xs:
        return 0
    return xs[-1] - xs[0] + 1


def test_assemblium_exported_pdf():
    out_dir = os.path.join(BUILD_DIR, "case_exported")
    os.makedirs(out_dir, exist_ok=True)
    html_path = os.path.join(out_dir, "sample.html")
    pdf_path = os.path.join(out_dir, "exported.pdf")

    with open(html_path, "w") as f:
        f.write(
            "<!doctype html><html><head><title>Export Test</title></head>"
            "<body style='background:#ffffff;color:#111111;font-family:sans-serif;padding:24px;'>"
            "<div style='background:#1f6feb;color:#ffffff;padding:16px;'>"
            "<h1>Assemblium PDF Roundtrip</h1></div>"
            "<p style='color:#24292f;'>Pure x86-64 assembly PDF export rendered natively in-browser.</p>"
            "<div style='background:#2da44e;color:#ffffff;padding:10px;width:320px;'>Vector &amp; Text Verified</div>"
            "<pre style='background:#f6f8fa;padding:8px;'>mov rax, 0x80</pre>"
            "</body></html>"
        )

    assert os.path.exists(ASSEMBLIUM_BIN), f"Missing {ASSEMBLIUM_BIN}; run make first"
    run_cmd([ASSEMBLIUM_BIN, "--headless", "--pdf", pdf_path, f"file://{html_path}"])
    assert os.path.exists(pdf_path) and os.path.getsize(pdf_path) > 200

    res = run_cmd([DRIVER_BIN, pdf_path, out_dir])
    info = parse_driver_output(res.stdout)
    assert "P0_100" in info and "CLOSED" in info, f"Unexpected driver output:\n{res.stdout}"
    p0 = info["P0_100"]
    assert p0["active"] == 1
    assert p0["page_count"] >= 1
    assert p0["page_w_pt"] == 612 and p0["page_h_pt"] == 792
    assert p0["drawn_ops"] >= 5, f"Expected >=5 drawn ops on exported PDF, got {p0}"
    assert info["CLOSED"]["active"] == 0

    img = Image.open(os.path.join(out_dir, "page0_100.png"))
    verify_toolbar_and_desk(img)
    buckets = count_color_buckets(img, (240, 140, 1040, 760))
    assert len(buckets) >= 4, f"Expected >=4 color buckets on exported PDF page, got {len(buckets)}"

    print(
        f"[PASS] Test 1 (Assemblium-exported PDF): pages={p0['page_count']}, "
        f"ops={p0['drawn_ops']}, color_buckets={len(buckets)}, content_h={p0['content_h']}"
    )


def test_multipage_rich_pdf():
    out_dir = os.path.join(BUILD_DIR, "case_multipage")
    os.makedirs(out_dir, exist_ok=True)
    pdf_path = os.path.join(out_dir, "multipage.pdf")

    objs = generate_multipage_pdf()
    pdf_bytes = build_classic_pdf(objs, root_obj=1)
    with open(pdf_path, "wb") as f:
        f.write(pdf_bytes)

    res = run_cmd([DRIVER_BIN, pdf_path, out_dir])
    info = parse_driver_output(res.stdout)
    for k in ("P0_100", "P0_75", "P0_125", "P1_100", "NAV_OK", "CLOSED"):
        assert k in info, f"Missing {k} in driver output:\n{res.stdout}"

    p0 = info["P0_100"]
    p0_75 = info["P0_75"]
    p0_125 = info["P0_125"]
    p1 = info["P1_100"]

    assert p0["page_count"] == 2 and p0["cur_page"] == 0 and p0["zoom_pct"] == 100
    assert p0["drawn_ops"] >= 10 and p0["drawn_imgs"] >= 1, f"Page 0 ops/imgs too low: {p0}"
    assert p1["cur_page"] == 1 and p1["drawn_ops"] >= 6 and p1["drawn_imgs"] >= 1, f"Page 1 ops/imgs too low: {p1}"
    assert p0_75["zoom_pct"] == 75 and p0_125["zoom_pct"] == 125
    assert p0_75["content_h"] < p0["content_h"] < p0_125["content_h"], (
        f"Zoom content_h not strictly increasing: {p0_75['content_h']}, {p0['content_h']}, {p0_125['content_h']}"
    )
    assert info["NAV_OK"]["cur_page"] == 0
    assert info["CLOSED"]["active"] == 0

    img0 = Image.open(os.path.join(out_dir, "page0_100.png"))
    img1 = Image.open(os.path.join(out_dir, "page1_100.png"))
    img75 = Image.open(os.path.join(out_dir, "page0_75.png"))
    img125 = Image.open(os.path.join(out_dir, "page0_125.png"))

    verify_toolbar_and_desk(img0)
    verify_toolbar_and_desk(img1)

    # Check zoom visibly changes rendered white page sheet width
    w75 = measure_page_sheet_width(img75, 160)
    w100 = measure_page_sheet_width(img0, 160)
    w125 = measure_page_sheet_width(img125, 160)
    assert w75 < w100 < w125, f"Zoom sheet widths not increasing: w75={w75}, w100={w100}, w125={w125}"

    # Verify Page 0 vs Page 1 have genuinely distinct rendered pixels
    px0, px1 = img0.load(), img1.load()
    diff_px = 0
    total_px = 0
    for y in range(140, 760, 2):
        for x in range(250, 1030, 2):
            total_px += 1
            if px0[x, y][:3] != px1[x, y][:3]:
                diff_px += 1
    diff_ratio = diff_px / total_px
    assert diff_ratio > 0.15, f"Page 1 vs Page 2 pixels too similar ({diff_ratio:.2%})"

    b0 = count_color_buckets(img0, (240, 140, 1040, 760))
    b1 = count_color_buckets(img1, (240, 140, 1040, 760))
    assert len(b0) >= 8, f"Expected >=8 color buckets on Page 1 (vectors+text+JPEG), got {len(b0)}"
    assert len(b1) >= 6, f"Expected >=6 color buckets on Page 2 (vectors+text+FlateImg), got {len(b1)}"

    print(
        f"[PASS] Test 2 (Multi-page FlateDecode + vectors + JPEG + FlateRGB): "
        f"p0_ops={p0['drawn_ops']} p0_imgs={p0['drawn_imgs']} buckets={len(b0)}, "
        f"p1_ops={p1['drawn_ops']} p1_imgs={p1['drawn_imgs']} buckets={len(b1)}, "
        f"p0_vs_p1_diff={diff_ratio:.1%}, zoom_widths={w75}/{w100}/{w125}"
    )


def test_pdf15_xref_stream_and_linear_fallback():
    objs = generate_multipage_pdf()

    # Case 3a: PDF 1.5+ compressed /XRef stream with PNG Up predictor (/Predictor 12)
    dir_15 = os.path.join(BUILD_DIR, "case_pdf15_xref")
    os.makedirs(dir_15, exist_ok=True)
    pdf15_path = os.path.join(dir_15, "pdf15_xstm.pdf")
    with open(pdf15_path, "wb") as f:
        f.write(build_pdf15_xref_stream(objs, root_obj=1))

    res15 = run_cmd([DRIVER_BIN, pdf15_path, dir_15])
    info15 = parse_driver_output(res15.stdout)
    assert info15["P0_100"]["page_count"] == 2
    assert info15["P0_100"]["drawn_imgs"] >= 1
    assert info15["P1_100"]["drawn_imgs"] >= 1
    print(
        f"[PASS] Test 3a (PDF 1.5+ /XRef stream + PNG Up predictor): "
        f"pages={info15['P0_100']['page_count']}, p0_ops={info15['P0_100']['drawn_ops']}, "
        f"p1_ops={info15['P1_100']['drawn_ops']}"
    )

    # Case 3b: Damaged xref -> graceful linear N G obj fallback scan
    dir_dmg = os.path.join(BUILD_DIR, "case_damaged_xref")
    os.makedirs(dir_dmg, exist_ok=True)
    dmg_path = os.path.join(dir_dmg, "damaged.pdf")
    raw = build_classic_pdf(objs, root_obj=1)
    # Strip xref table and corrupt startxref!
    xref_pos = raw.rfind(b"\nxref\n")
    assert xref_pos > 0
    corrupted = raw[:xref_pos] + b"\nstartxref\n99999999\n%%EOF\n"
    with open(dmg_path, "wb") as f:
        f.write(corrupted)

    res_dmg = run_cmd([DRIVER_BIN, dmg_path, dir_dmg])
    info_dmg = parse_driver_output(res_dmg.stdout)
    assert info_dmg["P0_100"]["page_count"] == 2
    assert info_dmg["P0_100"]["drawn_ops"] >= 10
    print(
        f"[PASS] Test 3b (Damaged xref linear fallback): "
        f"pages={info_dmg['P0_100']['page_count']}, p0_ops={info_dmg['P0_100']['drawn_ops']}"
    )


def main():
    assemble_and_check_budget()
    build_driver()
    test_assemblium_exported_pdf()
    test_multipage_rich_pdf()
    test_pdf15_xref_stream_and_linear_fallback()
    print("\nALL PDF VIEWER TESTS PASSED!")


if __name__ == "__main__":
    main()
