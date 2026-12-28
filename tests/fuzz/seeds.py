#!/usr/bin/env python3
"""Deterministic seed corpus generator for Assemblium parser robustness testing."""

import base64
import gzip
import io
import os
import struct
import zlib
from PIL import Image

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def _uleb(n: int) -> bytes:
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        out.append(b | 0x80 if n else b)
        if not n:
            break
    return bytes(out)


def _sleb(n: int) -> bytes:
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if (n == 0 and (b & 0x40) == 0) or (n == -1 and (b & 0x40) != 0):
            out.append(b)
            break
        out.append(b | 0x80)
    return bytes(out)


def _make_pil_images() -> dict:
    """Create small valid PNG, JPEG, GIF, and WebP images via Pillow."""
    seeds = {"png": [], "jpeg": [], "gif": [], "webp": []}
    for mode, size in [("RGBA", (16, 12)), ("RGB", (8, 8)), ("P", (10, 10)), ("L", (9, 7))]:
        img = Image.new(mode, size)
        if mode in ("RGBA", "RGB"):
            px = []
            for y in range(size[1]):
                for x in range(size[0]):
                    if mode == "RGBA":
                        px.append(((x * 17) & 255, (y * 23) & 255, ((x + y) * 11) & 255, 255 if (x + y) % 2 else 128))
                    else:
                        px.append(((x * 29) & 255, (y * 31) & 255, ((x ^ y) * 19) & 255))
            img.putdata(px)
        else:
            img.putdata([((x + y) * 7) & 255 for y in range(size[1]) for x in range(size[0])])
        buf = io.BytesIO()
        img.save(buf, format="PNG")
        seeds["png"].append(buf.getvalue())

    rgb = Image.new("RGB", (24, 16))
    rgb.putdata([((x * 11) & 255, (y * 15) & 255, ((x + y) * 7) & 255) for y in range(16) for x in range(24)])
    for sub in (0, 2):
        buf = io.BytesIO()
        rgb.save(buf, format="JPEG", quality=75, subsampling=sub)
        seeds["jpeg"].append(buf.getvalue())

    g1 = Image.new("P", (16, 16))
    g2 = Image.new("P", (16, 16))
    g1.putdata([(i * 3) & 255 for i in range(256)])
    g2.putdata([(i * 5 + 17) & 255 for i in range(256)])
    buf = io.BytesIO()
    g1.save(buf, format="GIF", save_all=True, append_images=[g2], duration=50, loop=0)
    seeds["gif"].append(buf.getvalue())

    buf = io.BytesIO()
    rgb.save(buf, format="WEBP", quality=75)
    seeds["webp"].append(buf.getvalue())

    return seeds


def _make_minimal_ttf() -> bytes:
    """Build a minimal valid SFNT TrueType font with head/hhea/maxp/hmtx/cmap/loca/glyf."""
    # Simple 1-contour glyph (triangle)
    glyf_g0 = struct.pack(">hhhhhHBBBBB", 1, 0, 0, 500, 700, 2, 0, 0x33, 0x33, 0x33, 0)
    glyf_g0 += struct.pack(">hhh", 0, 250, 250) + struct.pack(">hhh", 0, 700, -700)
    if len(glyf_g0) & 3:
        glyf_g0 += b"\x00" * (4 - (len(glyf_g0) & 3))

    head = bytearray(54)
    struct.pack_into(">IIHH", head, 0, 0x00010000, 0x00010000, 0, 0)
    struct.pack_into(">IH", head, 12, 0x5F0F3CF5, 0)
    struct.pack_into(">H", head, 18, 1000)  # unitsPerEm = 1000
    struct.pack_into(">hhhh", head, 36, 0, -200, 1000, 800)
    struct.pack_into(">h", head, 50, 0)  # indexToLocFormat = 0 (short)

    hhea = bytearray(36)
    struct.pack_into(">Ihhh", hhea, 0, 0x00010000, 800, -200, 0)
    struct.pack_into(">H", hhea, 34, 2)  # numOfLongHorMetrics = 2

    maxp = struct.pack(">IH", 0x00010000, 2) + b"\x00" * 26  # numGlyphs = 2
    hmtx = struct.pack(">HhHh", 500, 0, 600, 10)
    loca = struct.pack(">HHH", 0, 0, len(glyf_g0) // 2)

    # cmap format 4 mapping 'A' (65) -> glyph 1
    cmap_sub = struct.pack(
        ">HHHHHHHHHHHH",
        4, 24, 0, 4, 4, 1, 0,
        65, 0xFFFF, 0, 65, 0xFFFF,
    )
    cmap_sub = struct.pack(
        ">HHHHHHH HH H HH HH HH",
        4, 32, 0, 4, 4, 1, 0,
        65, 0xFFFF, 0,
        65, 0xFFFF,
        (-64) & 0xFFFF, 1,
        0, 0,
    )
    cmap = struct.pack(">HH HHI", 0, 1, 3, 1, 12) + cmap_sub

    tables = [
        (b"cmap", cmap),
        (b"glyf", glyf_g0),
        (b"head", bytes(head)),
        (b"hhea", bytes(hhea)),
        (b"hmtx", hmtx),
        (b"loca", loca),
        (b"maxp", maxp),
    ]
    tables.sort(key=lambda x: x[0])
    num = len(tables)
    offset = 12 + num * 16
    dir_bytes = bytearray(struct.pack(">IHHHH", 0x00010000, num, 64, 2, 48))
    body = bytearray()
    for tag, data in tables:
        padded = data + b"\x00" * ((4 - (len(data) & 3)) & 3)
        dir_bytes += struct.pack(">4sIII", tag, 0, offset, len(data))
        body += padded
        offset += len(padded)
    return bytes(dir_bytes + body)


def _make_woff1(sfnt: bytes) -> bytes:
    """Wrap an SFNT TrueType font into a valid WOFF 1.0 container."""
    flavor, num_tables = struct.unpack_from(">IH", sfnt, 0)
    entries = []
    comp_blobs = bytearray()
    off = 44 + num_tables * 20
    for i in range(num_tables):
        tag, csum, toff, tlen = struct.unpack_from(">4sIII", sfnt, 12 + i * 16)
        raw = sfnt[toff:toff + tlen]
        comp = zlib.compress(raw)
        blob = comp if len(comp) < len(raw) else raw
        entries.append(struct.pack(">4sIIII", tag, off, len(blob), tlen, csum))
        padded = blob + b"\x00" * ((4 - (len(blob) & 3)) & 3)
        comp_blobs += padded
        off += len(padded)
    hdr = struct.pack(
        ">4sIIHHIHHIIIII",
        b"wOFF", flavor, off, num_tables, 0, len(sfnt), 1, 0, 0, 0, 0, 0, 0,
    )
    return hdr + b"".join(entries) + bytes(comp_blobs)


def _make_brotli_uncompressed(data: bytes) -> bytes:
    """Encode an RFC 7932 valid Brotli stream using an uncompressed meta-block."""
    # WBITS=16 -> bit 0 = 0
    # ISLAST=1 (1 bit), ISLASTEMPTY=0 (1 bit), MNIBBLES=00 (2 bits => 4 nibbles)
    # MLEN-1 (16 bits), ISUNCOMPRESSED=1 (1 bit), pad to byte boundary, raw bytes
    if not data:
        return b"\x06"
    bits = 0
    nbits = 0

    def put(val, cnt):
        nonlocal bits, nbits
        bits |= (val & ((1 << cnt) - 1)) << nbits
        nbits += cnt

    put(0, 1)            # WBITS = 16
    put(1, 1)            # ISLAST = 1
    put(0, 1)            # ISLASTEMPTY = 0
    put(0, 2)            # MNIBBLES = 4
    put(len(data) - 1, 16)
    put(1, 1)            # ISUNCOMPRESSED = 1
    out = bytearray()
    while nbits > 0:
        out.append(bits & 0xFF)
        bits >>= 8
        nbits -= 8
    out.extend(data)
    return bytes(out)


def _make_woff2(sfnt: bytes) -> bytes:
    """Build a minimal WOFF2 container wrapping a Brotli-encoded table stream."""
    br = _make_brotli_uncompressed(sfnt)
    # 48-byte WOFF2 header + 1 simple directory entry + Brotli stream
    # Using raw non-transformed table flag (0x3F = arbitrary tag)
    entry = bytes([0x3F]) + b"head" + _uleb(min(len(sfnt), 54))
    total_len = 48 + len(entry) + len(br)
    hdr = struct.pack(
        ">4sIIHHIIHHIIIII",
        b"wOF2", 0x00010000, total_len, 1, 0,
        len(sfnt), len(br), 1, 0, 0, 0, 0, 0, 0,
    )
    return hdr + entry + br


def _extract_der_certs() -> list:
    """Extract a couple of real DER X.509 certificates from the system CA bundle."""
    path = "/etc/ssl/certs/ca-certificates.crt"
    if not os.path.isfile(path):
        return [b"\x30\x82\x01\x00" + b"\x00" * 32]
    text = open(path, "r", errors="ignore").read()
    certs = []
    pos = 0
    while len(certs) < 3:
        s = text.find("-----BEGIN CERTIFICATE-----", pos)
        if s < 0:
            break
        e = text.find("-----END CERTIFICATE-----", s)
        if e < 0:
            break
        b64 = text[s + 27:e]
        try:
            certs.append(base64.b64decode(b64))
        except Exception:
            pass
        pos = e + 25
    return certs or [b"\x30\x00"]


def _make_synth_wasm() -> bytes:
    def sec(sid, p): return bytes([sid]) + _uleb(len(p)) + p
    def vec(xs): return _uleb(len(xs)) + b"".join(xs)
    def sbytes(s): b = s.encode(); return _uleb(len(b)) + b
    def body(code):
        b = _uleb(0) + code + b"\x0B"
        return _uleb(len(b)) + b

    sec_type = sec(1, vec([bytes([0x60, 2, 0x7F, 0x7F, 1, 0x7F]), bytes([0x60, 0, 1, 0x7F])]))
    sec_func = sec(3, vec([_uleb(0), _uleb(1)]))
    sec_mem = sec(5, vec([bytes([0x01]) + _uleb(1) + _uleb(2)]))
    sec_exp = sec(7, vec([sbytes("add") + b"\x00\x00", sbytes("main") + b"\x00\x01"]))
    c0 = b"\x20\x00\x20\x01\x6A"
    c1 = b"\x41\x00\x41\x2A\x36\x02\x00\x41\x00\x28\x02\x00"
    sec_code = sec(10, vec([body(c0), body(c1)]))
    sec_data = sec(11, vec([b"\x00\x41\x10\x0B\x04TEST"]))
    return b"\x00asm\x01\x00\x00\x00" + sec_type + sec_func + sec_mem + sec_exp + sec_code + sec_data


def _read_trunc(rel: str, max_bytes: int = 8192) -> bytes:
    p = os.path.join(REPO_ROOT, rel)
    if os.path.isfile(p):
        with open(p, "rb") as f:
            return f.read(max_bytes)
    return b""


def _make_adam7_png() -> bytes:
    """Build a valid Adam7-interlaced RGBA PNG with tRNS/PLTE variants."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    w, h = 9, 9
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 1)  # interlace=1 (Adam7)
    # 7 Adam7 passes for 9x9: (2x2), (1x2), (3x1), (2x2), (5x2), (4x5), (9x4)
    passes = [(2, 2), (1, 2), (3, 1), (2, 2), (5, 2), (4, 5), (9, 4)]
    raw = bytearray()
    for pw, ph in passes:
        for y in range(ph):
            raw.append(y % 5)  # filter 0..4
            raw.extend(bytes([(x * 31 + y * 17) & 255 for x in range(pw * 4)]))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw))) + chunk(b"IEND", b"")


def _make_compound_ttf() -> bytes:
    """Build an SFNT TrueType font with a cyclic compound glyph and cmap format 12."""
    # Glyph 1: compound referencing glyph 1 (cyclic!) + glyph 2
    comp_g1 = struct.pack(">hhhhhHHbbHHbb", -1, 0, 0, 500, 700, 0x0022, 1, 10, 10, 0x0002, 2, 0, 0)
    # Glyph 2: simple 1-contour triangle
    simp_g2 = struct.pack(">hhhhhHBBBBB", 1, 0, 0, 400, 600, 2, 0, 0x33, 0x33, 0x33, 0)
    simp_g2 += struct.pack(">hhh", 0, 200, 200) + struct.pack(">hhh", 0, 600, -600)
    if len(comp_g1) & 3:
        comp_g1 += b"\x00" * (4 - (len(comp_g1) & 3))
    if len(simp_g2) & 3:
        simp_g2 += b"\x00" * (4 - (len(simp_g2) & 3))
    glyf = comp_g1 + simp_g2

    head = bytearray(54)
    struct.pack_into(">IIHH", head, 0, 0x00010000, 0x00010000, 0, 0)
    struct.pack_into(">IH", head, 12, 0x5F0F3CF5, 0)
    struct.pack_into(">H", head, 18, 1000)
    struct.pack_into(">hhhh", head, 36, 0, -200, 1000, 800)
    struct.pack_into(">h", head, 50, 1)  # indexToLocFormat = 1 (long 32-bit offsets)

    hhea = bytearray(36)
    struct.pack_into(">Ihhh", hhea, 0, 0x00010000, 800, -200, 0)
    struct.pack_into(">H", hhea, 34, 3)

    maxp = struct.pack(">IH", 0x00010000, 3) + b"\x00" * 26
    hmtx = struct.pack(">HhHhHh", 500, 0, 600, 10, 550, 5)
    loca = struct.pack(">IIII", 0, 0, len(comp_g1), len(glyf))

    # cmap format 12 (full Unicode) mapping 'A'..'B' -> glyphs 1..2
    cmap12 = struct.pack(">HHIII III", 12, 0, 28, 0, 1, 65, 66, 1)
    cmap = struct.pack(">HH HHI", 0, 1, 3, 10, 12) + cmap12

    tables = [
        (b"cmap", cmap),
        (b"glyf", glyf),
        (b"head", bytes(head)),
        (b"hhea", bytes(hhea)),
        (b"hmtx", hmtx),
        (b"loca", loca),
        (b"maxp", maxp),
    ]
    tables.sort(key=lambda x: x[0])
    num = len(tables)
    offset = 12 + num * 16
    dir_bytes = bytearray(struct.pack(">IHHHH", 0x00010000, num, 64, 2, 48))
    body = bytearray()
    for tag, data in tables:
        padded = data + b"\x00" * ((4 - (len(data) & 3)) & 3)
        dir_bytes += struct.pack(">4sIII", tag, 0, offset, len(data))
        body += padded
        offset += len(padded)
    return bytes(dir_bytes + body)


def _make_woff2_full(sfnt: bytes) -> bytes:
    """Build a valid multi-table WOFF2 container with non-transformed SFNT tables."""
    flavor, num_tables = struct.unpack_from(">IH", sfnt, 0)
    # Known WOFF2 table tag indices: cmap=0, head=1, hhea=2, hmtx=3, maxp=4, glyf=10, loca=11
    known = {b"cmap": 0, b"head": 1, b"hhea": 2, b"hmtx": 3, b"maxp": 4, b"glyf": 10, b"loca": 11}
    dir_entries = bytearray()
    stream_data = bytearray()
    for i in range(num_tables):
        tag, _, toff, tlen = struct.unpack_from(">4sIII", sfnt, 12 + i * 16)
        raw = sfnt[toff:toff + tlen]
        if tag in known:
            idx = known[tag]
            # For glyf/loca set transform version=3 (null/untransformed); others 0
            flags = idx | (0xC0 if tag in (b"glyf", b"loca") else 0)
            dir_entries.append(flags)
        else:
            dir_entries.append(0x3F)
            dir_entries.extend(tag)
        dir_entries.extend(_uleb(tlen))
        stream_data.extend(raw)
    br = _make_brotli_uncompressed(bytes(stream_data))
    total_len = 48 + len(dir_entries) + len(br)
    hdr = struct.pack(
        ">4sIIHHIIHHIIIII",
        b"wOF2", flavor, total_len, num_tables, 0,
        len(sfnt), len(br), 1, 0, 0, 0, 0, 0, 0,
    )
    return hdr + bytes(dir_entries) + br


def _make_adv_media_seeds() -> dict:
    """Structured edge-case media, font, compression, TLS, and protocol inputs."""
    def png_chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    # PNG: huge dims, 0x0 dims, oversized PLTE/tRNS
    png_huge = b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", struct.pack(">IIBBBBB", 0x7FFFFFFF, 0x7FFFFFFF, 8, 6, 0, 0, 0)) + png_chunk(b"IEND", b"")
    png_zero = b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", struct.pack(">IIBBBBB", 0, 0, 8, 3, 0, 0, 0)) + png_chunk(b"PLTE", b"\x00" * 900) + png_chunk(b"tRNS", b"\x80" * 300) + png_chunk(b"IEND", b"")

    # JPEG: zero DQT + 65535x65535 SOF0 + 0x0 SOF0
    jpeg_bad = (
        b"\xFF\xD8"
        b"\xFF\xDB\x00\x43\x00" + b"\x00" * 64 +
        b"\xFF\xC0\x00\x11\x08\xFF\xFF\xFF\xFF\x03\x01\x00\x00\x02\x11\x00\x03\x11\x00"
        b"\xFF\xDA\x00\x0C\x03\x01\x00\x02\x11\x03\x11\x00\x3F\x00\xAA\xBB\xFF\xD9"
    )
    jpeg_zero = b"\xFF\xD8\xFF\xC0\x00\x0B\x08\x00\x00\x00\x00\x01\x01\x11\x00\xFF\xDA\x00\x08\x01\x01\x00\x00\x3F\x00\x00\xFF\xD9"

    # GIF: LZW minCodeSize=12 / 0 + clear/EOI storm + huge frame rect
    gif_bad = (
        b"GIF89a" + struct.pack("<HHBBB", 16, 16, 0x80, 0, 0) + b"\x00" * 6 +
        b"\x2C" + struct.pack("<HHHHB", 8, 8, 65535, 65535, 0) +
        bytes([12, 8, 0x00, 0x10, 0x00, 0x10, 0x01, 0x10, 0xFF, 0xFF, 0x00, 0x3B])
    )

    # WOFF1 with huge origLength & WOFF2 with overlong UIntBase128
    woff1_huge = struct.pack(">4sIIHHIHHIIIII", b"wOFF", 0x00010000, 100, 1, 0, 0x7FFFFFFF, 1, 0, 0, 0, 0, 0, 0) + b"head" + struct.pack(">IIII", 64, 10, 0x7FFFFFFF, 0) + b"\x78\x9c\x03\x00\x00\x00\x00\x01"
    woff2_bad = struct.pack(">4sIIHHIIHHIIIII", b"wOF2", 0x00010000, 80, 1, 0, 0x7FFFFFFF, 16, 1, 0, 0, 0, 0, 0, 0) + bytes([0x0A, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01]) + b"\x06" * 16

    # ASN.1: deep SEQUENCE nesting + huge length encoding
    asn1_deep = b"\x30\x82\x02\x00" * 64 + b"\x00" * 32
    asn1_huge = b"\x30\x84\xFF\xFF\xFF\xFF\x30\x80\x02\x84\x7F\xFF\xFF\xFF\x00"

    # HPACK / QPACK overlong varints + bad Huffman EOS
    hpack_bad = bytes([0x80, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F, 0x40, 0x84, 0xFF, 0xFF, 0xFF, 0xFF])
    qpack_bad = bytes([0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F, 0x00, 0x5F, 0xFF, 0xFF, 0x7F, 0x84, 0xFF, 0xFF, 0xFF, 0xFF])

    # Brotli / inflate bombs & bad Huffman
    br_bad = bytes([0xFF] * 32)
    inf_bad = bytes([0x1F, 0x8B, 0x08, 0x1F, 0, 0, 0, 0, 0, 0, 0xFF, 0xFF, 0x04, 0xFF, 0xFF, 0xFF, 0xFF, 0x00])

    return {
        "png": [png_huge, png_zero],
        "jpeg": [jpeg_bad, jpeg_zero],
        "gif": [gif_bad],
        "woff_woff2": [woff1_huge, woff2_bad],
        "tls13_x509_mlkem768": [asn1_deep, asn1_huge],
        "h2_hpack": [hpack_bad],
        "quic_h3": [qpack_bad],
        "brotli": [br_bad],
        "gzip_inflate": [inf_bad],
    }


def _make_adv_wasm_seeds() -> list:
    """Edge-case WASM binaries: stack underflow, huge memory, br_table, bad opcodes, loops."""
    def sec(sid, p): return bytes([sid]) + _uleb(len(p)) + p
    def vec(xs): return _uleb(len(xs)) + b"".join(xs)
    def sbytes(s): b = s.encode(); return _uleb(len(b)) + b
    def body(code, locals_bytes=b"\x00"):
        b = locals_bytes + code + b"\x0B"
        return _uleb(len(b)) + b

    seeds = []
    t1 = sec(1, vec([b"\x60\x00\x01\x7F"]))
    f1 = sec(3, vec([b"\x00"]))
    m1 = sec(5, vec([b"\x01" + _uleb(1) + _uleb(65535)]))
    e1 = sec(7, vec([sbytes("main") + b"\x00\x00"]))
    c1 = sec(10, vec([body(b"\x41" + _sleb(-2147483648) + b"\x41" + _sleb(-1) + b"\x6D")]))
    seeds.append(b"\x00asm\x01\x00\x00\x00" + t1 + f1 + m1 + e1 + c1)

    c2 = sec(10, vec([body(b"\x02\x40\x02\x40\x41\x05\x0E\x02\x00\x01\x00\x0B\x0B\x41\x01")]))
    seeds.append(b"\x00asm\x01\x00\x00\x00" + t1 + f1 + e1 + c2)

    c3 = sec(10, vec([body(b"\x6A\x6B\x6C\x6D")]))
    seeds.append(b"\x00asm\x01\x00\x00\x00" + t1 + f1 + e1 + c3)

    # 4. Deep block nesting (520 blocks > WCF_MAX) + unary underflow + if-without-else result
    c4 = sec(10, vec([body(b"\x02\x40" * 520 + b"\x0B" * 520 + b"\x41\x00")]))
    seeds.append(b"\x00asm\x01\x00\x00\x00" + t1 + f1 + e1 + c4)

    c5 = sec(10, vec([body(b"\x41\x00\x04\x7F\x41\x01\x0B")]))
    seeds.append(b"\x00asm\x01\x00\x00\x00" + t1 + f1 + e1 + c5)

    # 5. i64.div_s INT64_MIN/-1 + bulk memory OOB + NaN trunc
    c6 = sec(10, vec([body(b"\x42" + _sleb(-(1 << 63)) + b"\x42" + _sleb(-1) + b"\x7F\xA7")]))
    seeds.append(b"\x00asm\x01\x00\x00\x00" + t1 + f1 + m1 + e1 + c6)

    c7 = sec(10, vec([body(b"\x41\x7F\x41\x7F\x41\xFF\x01\xFC\x0A\x00\x00\x41\x00")]))
    seeds.append(b"\x00asm\x01\x00\x00\x00" + t1 + f1 + m1 + e1 + c7)
    return seeds


def generate_seed_dir(seed_root: str) -> None:
    """Populate seed_root/<target>/000.bin ... for all 17 subsystems."""
    pil = _make_pil_images()
    ttf_min = _make_minimal_ttf()
    ttf_comp = _make_compound_ttf()
    woff1_min = _make_woff1(ttf_min)
    woff2_min = _make_woff2(ttf_min)
    woff2_full = _make_woff2_full(ttf_min)
    woff2_comp = _make_woff2_full(ttf_comp)

    corpus = {
        "html": [
            b"<!DOCTYPE html><html><head><title>T</title><style>p{color:#f00}</style></head><body><div id='a' class='b'>Hello &amp; &#x41;</div><p>World</p></body></html>",
            _read_trunc("demo/acid1.html", 4096),
            _read_trunc("tests/fixtures/acid2_w3c.html", 4096),
            b"data:text/html;base64,PGgxPkhlbGxvPC9oMT4=",
            b"<table><tr><td><a href='https://x.y'>link</a></td></tr></table><!-- comment --><script>1+1</script>",
        ],
        "css": [
            b"body { background: #123456; color: rgba(10,20,30,0.5); margin: 10px 20px; padding: calc(10px + 2em); }",
            b"@font-face { font-family: 'F'; src: url('a.woff2'); } @media (min-width: 100px) { .a > #b:hover::before { display: flex; flex-direction: column; } }",
            b":root { --c: #abcdef; } div.x[data-k='v'] { color: var(--c); border: 2px solid red !important; border-radius: 8px; box-shadow: 0 2px 4px #000; }",
            b"/* comment */ @keyframes k { from { opacity: 0; } to { opacity: 1; } } ul li:nth-child(2n+1) { grid-template-columns: repeat(3, 1fr); }",
            # Phase 7 CSS4 adversarial seeds (@layer, @supports, @container, @scope, nesting &, oklch/color-mix, escaped Tailwind, grid-template-areas)
            b"@layer base, components, utilities; @layer utilities { .lg\\:flex { display: flex; gap: clamp(4px, 2vw, 24px); } .w-1\\/2 { width: 50%; } } @layer base { :is(div, p):not(.hidden):has(> span) { color: oklch(0.65 0.2 240 / 0.9); background: linear-gradient(135deg, color-mix(in srgb, #673ab8 70%, white), rgb(10 20 30 / 50%)); } }",
            b"@supports (display: grid) and (not (color: nope)) { @container (min-width: 200px) { .card { display: grid; grid-template: auto / 15.5rem minmax(0, 1fr); grid-template-areas: 'hdr hdr' 'nav main'; & > .h { grid-area: hdr; } & .title { font-weight: 700; &::before { content: \"\\25b3\"; } } } } }",
            b"@import url('/light.css'); @import url('/dark.css') (prefers-color-scheme: dark); @scope (.a) to (.b) { :where(a, button) { background: radial-gradient(circle, hsl(210 90% 55%), transparent); transform: translate3d(-50%, 12%, 0) scale(1.1); } }",
            b":root { --a: var(--b, var(--c, #123456)); --b: var(--a); } .sr-only { position: absolute; width: 1px; height: 1px; clip: rect(0,0,0,0); clip-path: inset(50%); overflow: hidden; }",
        ],
        "png": pil["png"] + [_make_adam7_png(), _read_trunc("demo/logo.png", 8192)],
        "jpeg": pil["jpeg"],
        "gif": pil["gif"] + [_read_trunc("demo/assemblium-demo.gif", 4096)],
        "svg": [
            b'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="64" height="64"><g transform="translate(5,5) scale(1.2)"><rect x="2" y="2" width="40" height="30" rx="4" fill="#0af"/><circle cx="50" cy="50" r="20" stroke="#f00" stroke-width="2"/><path d="M10 10 L40 10 Q50 50 80 20 C85 30 90 40 70 80 Z" fill="none" stroke="#0f0"/></g></svg>',
            b'<svg viewBox="0 0 200 200"><polygon points="0,0 100,20 50,90" fill="url(#g)"/><defs><linearGradient id="g"><stop offset="0%" stop-color="#f00"/><stop offset="100%" stop-color="#00f"/></linearGradient></defs><text x="10" y="30">Hi</text></svg>',
            b'<svg width="100%" height="100%" viewBox="-10.5 -9.45 21 18.9" fill="none"><defs><symbol id="ic" viewBox="0 0 16 16"><path fill-rule="evenodd" d="M8 0a8 8 0 100 16A8 8 0 008 0zM4 8a4 4 0 118 0 4 4 0 01-8 0z" fill="currentColor"/></symbol></defs><circle cx="0" cy="0" r="2" fill="currentColor"/><g stroke="currentColor" stroke-width="1"><ellipse rx="10" ry="4.5"/><ellipse rx="10" ry="4.5" transform="rotate(60)"/><ellipse rx="10" ry="4.5" transform="rotate(120)"/></g><use href="#ic" x="-4" y="-4" width="8" height="8"/></svg>',
        ],
        "bidi": [
            "العربية".encode("utf-8"),
            "مرحبا بالعالم - لا إلٰه - Google offered in: العربية Français Español".encode("utf-8"),
            "שלום עולם 12345 Assemblium v0.7.0 العربية!".encode("utf-8"),
            ("لا" * 300).encode("utf-8"),
            b"\xd8\xa7\xd9\x84\xff\xfe\xc0\x80\xf4\x8f\xbf\xbf\xd7\x90",
        ],
        "vp8_webp_webm": pil["webp"] + [_read_trunc("demo/clip.webm", 16384)],
        "ttf": [ttf_min, ttf_comp],
        "woff_woff2": [woff1_min, woff2_min, woff2_full, woff2_comp, ttf_min, ttf_comp],
        "brotli": [
            b"\x06",
            _make_brotli_uncompressed(b"Hello Assemblium Brotli RFC 7932!"),
            _make_brotli_uncompressed(b"A" * 512),
            b"\x1b\x0b\x00\xf8\x25\x56\x2d\x80\x52\x0c\x00",
            b"\x0b\x02\x80\x68\x65\x6c\x6c\x6f\x03",
            b"\x1f\x8b\x00\xf8\x05\x00\x00\x00",
        ],
        "gzip_inflate": [
            gzip.compress(b"Hello Assemblium gzip payload " * 16),
            zlib.compress(b"Hello Assemblium zlib payload " * 16),
            zlib.compress(b"Raw deflate stream data 0123456789 " * 12)[2:-4],
            gzip.compress(b""),
        ],
        "tls13_x509_mlkem768": _extract_der_certs(),
        "h2_hpack": [
            bytes([0x88, 0x5F, 0x09]) + b"text/html" + bytes([0x40, 0x04]) + b"x-id" + bytes([0x03]) + b"123",
            bytes([0x20, 0x82, 0x84, 0x86, 0x41, 0x8A, 0x0B, 0xE2, 0x5C, 0x0B, 0x89, 0x70, 0xFF]),
            bytes([0xF1, 0xE3, 0xC2, 0xE5, 0xF2, 0x3A, 0x6B, 0xA0, 0xAB, 0x90, 0xF4, 0xFF]),
        ],
        "quic_h3": [
            bytes([0x00, 0x01, 0x02, 0x05, 0x01, 0x00, 0x00, 0x06, 0x00, 0x04, 1, 2, 3, 4, 0x0F, 0x00, 0x00, 0x03, 0x41, 0x42, 0x43]),
            bytes([0x00, 0x00, 0xD9, 0x5F, 0x1D, 0x09]) + b"text/html",
            bytes([0x25, 0x7B, 0xBD, 0x9D, 0x7F, 0x3E, 0x7D, 0xC2, 0x19, 0x7C, 0x5E, 0xFF, 0x14, 0xE8, 0x8C]),
            bytes([0x06, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x0F, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]),
        ],
        "webrtc": [
            (
                b"v=0\r\no=- 123456 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n"
                b"m=application 9 UDP/DTLS/SCTP webrtc-datachannel\r\n"
                b"c=IN IP4 127.0.0.1\r\n"
                b"a=ice-ufrag:abcd\r\na=ice-pwd:0123456789abcdef01234567\r\n"
                b"a=fingerprint:sha-256 00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF\r\n"
                b"a=setup:active\r\na=sctp-port:5000\r\n"
                b"a=candidate:1 1 UDP 2122260223 127.0.0.1 45678 typ host\r\n"
            ),
            b"a=fingerprint:sha-256 " + b"ZZ:" * 100 + b"\r\na=candidate:" + b"9" * 4096 + b"\r\n",
        ],
        "js": [
            b"let a = [1,2,3].map(x => x * 2); JSON.stringify({a: a, b: 'hi'});",
            b"function f(n){return n<=1?n:f(n-1)+f(n-2);} f(6);",
            b"try { new RegExp('([a-z]+)\\1', 'gi').test('abcabc'); } catch(e) { e.message; }",
            b"let p = new Proxy({x:1}, { get(t,k){ return t[k] || 42; } }); p.x + p.y;",
            b'{"a":[1,2,{"b":true,"c":null,"d":"\\u0041\\n"}]}',
            b"let {a, b: [c, ...d]} = {a: 1, b: [2, 3, 4]}; a + c + d.length;",
            b"for (let i = 0; i < 5; i++) { if (i === 3) break; } switch(2){case 1:break;default:42;}",
        ],
        "wasm_jit": [
            _make_synth_wasm(),
            *_make_adv_wasm_seeds(),
            _read_trunc("demo/mandelbrot.wasm", 8192),
            _read_trunc("demo/doom.wasm", 24576),
        ],
        "mp4": [
            b"\x00\x00\x00\x18ftypisom\x00\x00\x02\x00isomavc1\x00\x00\x00\x08moov",
            b"\x00\x00\x00\x14ftypmp42\x00\x00\x00\x00mp42\x00\x00\x00\x20moov\x00\x00\x00\x18trak\x00\x00\x00\x10mdia\x00\x00\x00\x08minf",
            _read_trunc("demo/assemblium-demo.mp4", 16384),
        ],
        "h264": [
            b"\x00\x00\x00\x01\x67\x42\x00\x1e\x9a\x74\x05\x01\xed\x00\x80\x00\x00\x00\x01\x68\xce\x3c\x80\x00\x00\x00\x01\x65\x88\x84\x21\xa0",
            b"\x00\x00\x01\x67\x42\xc0\x0d\xd9\x00\xa0\x47\xfe\xb0\x11\x00\x00\x03\x00\x01\x00\x00\x03\x00\x3c\x0f\x14\x29\x96\x00\x00\x01\x68\xeb\xe3\xcb\x22\xc0",
        ],
        "audio_dec": [
            b"RIFF\x34\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x02\x00\x44\xac\x00\x00\x10\xb1\x02\x00\x04\x00\x10\x00data\x10\x00\x00\x00" + b"\x00\x10\x00\xf0" * 4,
            b"RIFF\x40\x00\x00\x00WAVEfmt \x14\x00\x00\x00\x11\x00\x01\x00\x44\xac\x00\x00\x00\x00\x00\x00\x08\x00\x04\x00\x02\x00\x09\x00data\x10\x00\x00\x00" + b"\x12\x34\x56\x78" * 4,
        ],
        "wgsl_jit": [
            b"@group(0) @binding(0) var<storage, read_write> outBuf: array<f32>;\n@compute @workgroup_size(8) fn main(@builtin(global_invocation_id) gid: vec3<u32>) { let i = gid.x; outBuf[i] = clamp(sqrt(abs(outBuf[i])) * 2.5 + 1.0, 0.0, 100.0); }\n",
            b"@fragment fn fs_main(@builtin(position) p: vec4f) -> @location(0) vec4f { let uv = p.xy / 320.0; return vec4f(uv.x, uv.y, sin(uv.x + uv.y), 1.0); }\n",
        ],
        "extensions_mv3": [
            b"https://ads.doubleclick.net/pagead/ad-banner.js?id=123",
            b"https://www.google-analytics.com/analytics.js",
            b"https://example.com/static/tracker.js?v=1",
            b"http://127.0.0.1:8080/index.html",
        ],
        "vp8_enc": [
            bytes([(i * 13) & 255 for i in range(64 * 64 * 4)]),
            bytes([((i // 4) ^ (i * 7)) & 255 for i in range(32 * 32 * 4)]),
        ],
        "pdf_view": [
            b"%PDF-1.4\n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >> endobj\n4 0 obj << /Length 44 >> stream\nBT /F1 18 Tf 72 720 Td (Hello PDF!) Tj ET\nendstream endobj\nxref\n0 5\n0000000000 65535 f \n0000000009 00000 n \n0000000058 00000 n \n0000000115 00000 n \n0000000202 00000 n \ntrailer << /Size 5 /Root 1 0 R >>\nstartxref\n296\n%%EOF\n",
            b"%PDF-1.5\n1 0 obj << /Type /XRef /W [1 2 1] /Size 2 /Length 8 >> stream\n\x00\x00\x00\xff\x01\x00\x09\x00\nendstream endobj\nstartxref\n9\n%%EOF\n",
        ],
    }

    adv = _make_adv_media_seeds()
    for k, vals in adv.items():
        if k in corpus:
            corpus[k].extend(vals)

    # Include a slice of system DejaVuSans.ttf if available (capped to keep fuzzing fast)
    sys_ttf = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
    if os.path.isfile(sys_ttf):
        # Also keep full path available or first 64KB chunk for table-offset corruption
        with open(sys_ttf, "rb") as f:
            corpus["ttf"].append(f.read(65536))

    for name, items in corpus.items():
        d = os.path.join(seed_root, name)
        os.makedirs(d, exist_ok=True)
        idx = 0
        for blob in items:
            if not blob:
                continue
            with open(os.path.join(d, f"{idx:03d}.bin"), "wb") as f:
                f.write(blob)
            idx += 1


if __name__ == "__main__":
    out = os.path.join(REPO_ROOT, "build", "fuzz", "seeds")
    generate_seed_dir(out)
    print(f"Generated seeds in {out}")
