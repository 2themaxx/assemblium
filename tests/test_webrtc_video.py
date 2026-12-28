#!/usr/bin/env python3
"""Comprehensive verification suite for Assemblium v0.8.0 Live WebRTC Video Call.

Tests:
  1. Assembles src/net/vp8_enc.asm and src/net/webrtc.asm with NASM and verifies
     that (.text + .rodata) of vp8_enc.o + delta in webrtc.o <= 35 KB (35,840 B).
  2. Pure-ASM VP8 Keyframe Encoder round-trip through BOTH Assemblium's own
     vp8_decode_frame (build/rel/render/vp8.o) AND ffmpeg/libvpx across 5 distinct
     animated frames (160x120 and 320x240), asserting >= 30 dB PSNR on every frame.
  3. Two separate OS processes performing live SDP (m=video 9 UDP/TLS/RTP/SAVPF 96 +
     a=rtpmap:96 VP8/90000) + STUN/ICE + DTLS 1.3 + EXTRACTOR-dtls_srtp +
     SRTP AES-128-GCM encrypted VP8 video call over loopback UDP:
       - Process A encodes & sends 5 distinct animated 320x240 frames
       - Process B authenticates, decrypts, reassembles & decodes all 5 frames
       - Verifies >= 30 dB PSNR on every received frame and motion across frames
       - Verifies a tampered SRTP packet is rejected fail-closed (returns -1,
         srtp_auth_fail increments, rx_frames unchanged)
  4. Backward compatibility: links a temporary Assemblium binary in build/test/
     using the updated webrtc.o + vp8_enc.o and runs tests/test_webrtc.py to verify
     existing DataChannel functionality continues passing 100%.

Uses Python standard library only.
"""

import ctypes
import glob
import math
import multiprocessing as mp
import os
import re
import shutil
import socket
import struct
import subprocess
import sys
import time


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD_TEST = os.path.join(REPO_ROOT, "build", "test")
SIZE_BUDGET_BYTES = 35 * 1024  # 35 KB combined budget
BASELINE_WEBRTC_TEXT_RODATA = 13301  # baseline webrtc.o (.text + .rodata)


class ImageAsset(ctypes.Structure):
    _fields_ = [
        ("pixels", ctypes.c_void_p),
        ("alloc_size", ctypes.c_size_t),
        ("width", ctypes.c_int32),
        ("height", ctypes.c_int32),
        ("src_ptr", ctypes.c_void_p),
        ("src_len", ctypes.c_int32),
        ("valid", ctypes.c_int32),
        ("pad", ctypes.c_int64),
    ]


class SrtpStats(ctypes.Structure):
    _fields_ = [
        ("tx_frames", ctypes.c_uint32),
        ("rx_frames", ctypes.c_uint32),
        ("tx_pkts", ctypes.c_uint32),
        ("rx_pkts", ctypes.c_uint32),
        ("srtp_auth_ok", ctypes.c_uint32),
        ("srtp_auth_fail", ctypes.c_uint32),
        ("last_vp8_bytes", ctypes.c_uint32),
        ("srtp_active", ctypes.c_uint32),
    ]


def section_text_rodata_size(obj_path: str) -> int:
    out = subprocess.check_output(["objdump", "-h", obj_path], text=True)
    total = 0
    for line in out.splitlines():
        parts = line.split()
        if len(parts) >= 3 and parts[1] in (".text", ".rodata"):
            total += int(parts[2], 16)
    return total


def calc_psnr_bgra(src: bytes, dst: bytes) -> float:
    assert len(src) == len(dst), f"Length mismatch: {len(src)} vs {len(dst)}"
    mse = 0.0
    n = len(src) // 4
    for i in range(0, len(src), 4):
        db = src[i] - dst[i]
        dg = src[i + 1] - dst[i + 1]
        dr = src[i + 2] - dst[i + 2]
        mse += db * db + dg * dg + dr * dr
    mse /= (n * 3)
    if mse == 0.0:
        return 99.0
    return 10.0 * math.log10((255.0 * 255.0) / mse)


def assemble_and_link() -> tuple[str, int, int, int]:
    os.makedirs(BUILD_TEST, exist_ok=True)
    vp8_enc_o = os.path.join(BUILD_TEST, "vp8_enc.o")
    webrtc_o = os.path.join(BUILD_TEST, "webrtc.o")
    so_path = os.path.join(BUILD_TEST, "libwebrtc_video.so")

    subprocess.check_call(
        ["nasm", "-f", "elf64", "-Iinclude/", "src/net/vp8_enc.asm", "-o", vp8_enc_o],
        cwd=REPO_ROOT,
    )
    subprocess.check_call(
        ["nasm", "-f", "elf64", "-Iinclude/", "src/net/webrtc.asm", "-o", webrtc_o],
        cwd=REPO_ROOT,
    )

    vp8_enc_sz = section_text_rodata_size(vp8_enc_o)
    webrtc_sz = section_text_rodata_size(webrtc_o)
    orig_webrtc_o = os.path.join(REPO_ROOT, "build", "rel", "net", "webrtc.o")
    base_sz = (
        section_text_rodata_size(orig_webrtc_o)
        if os.path.exists(orig_webrtc_o)
        else BASELINE_WEBRTC_TEXT_RODATA
    )
    # If orig_webrtc_o already equals our updated object, use recorded baseline
    if base_sz == webrtc_sz:
        base_sz = BASELINE_WEBRTC_TEXT_RODATA
    webrtc_delta = max(0, webrtc_sz - base_sz)

    # Link standalone shared library containing our pure-ASM WebRTC + VP8 enc/dec + crypto
    objs = [
        vp8_enc_o,
        webrtc_o,
        os.path.join(REPO_ROOT, "build", "rel", "render", "vp8.o"),
        os.path.join(REPO_ROOT, "build", "rel", "net", "tls13.o"),
        os.path.join(REPO_ROOT, "build", "rel", "net", "quic.o"),
        os.path.join(REPO_ROOT, "build", "rel", "net", "inflate.o"),
        os.path.join(REPO_ROOT, "build", "rel", "net", "mlkem768.o"),
        os.path.join(REPO_ROOT, "build", "rel", "net", "x509.o"),
        os.path.join(REPO_ROOT, "build", "rel", "mem.o"),
        os.path.join(REPO_ROOT, "build", "rel", "util.o"),
        os.path.join(REPO_ROOT, "build", "rel", "sys.o"),
    ]
    subprocess.check_call(
        ["ld", "-shared", "-Bsymbolic", "-z", "noexecstack", *objs, "-o", so_path],
        cwd=REPO_ROOT,
    )
    return so_path, vp8_enc_sz, webrtc_sz, webrtc_delta


def load_lib(so_path: str) -> ctypes.CDLL:
    lib = ctypes.CDLL(so_path)
    lib.vp8_enc_test_pattern.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lib.vp8_enc_test_pattern.restype = None

    lib.vp8_encode_keyframe.argtypes = [
        ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_void_p, ctypes.c_size_t
    ]
    lib.vp8_encode_keyframe.restype = ctypes.c_ssize_t

    lib.vp8_decode_frame.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p]
    lib.vp8_decode_frame.restype = ctypes.c_ssize_t

    lib.mem_free_pages.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    lib.mem_free_pages.restype = None

    lib.webrtc_create_peer.argtypes = []
    lib.webrtc_create_peer.restype = ctypes.c_int

    lib.webrtc_enable_video.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lib.webrtc_enable_video.restype = ctypes.c_int

    lib.webrtc_create_offer.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_int]
    lib.webrtc_create_offer.restype = ctypes.c_ssize_t

    lib.webrtc_create_answer.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_int]
    lib.webrtc_create_answer.restype = ctypes.c_ssize_t

    lib.webrtc_set_remote_desc.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_int]
    lib.webrtc_set_remote_desc.restype = ctypes.c_int

    lib.webrtc_connect_step.argtypes = [ctypes.c_int, ctypes.c_int]
    lib.webrtc_connect_step.restype = ctypes.c_int

    lib.webrtc_send_video_frame.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_int, ctypes.c_int]
    lib.webrtc_send_video_frame.restype = ctypes.c_int

    lib.webrtc_recv_video_frame.argtypes = [ctypes.c_int, ctypes.c_void_p]
    lib.webrtc_recv_video_frame.restype = ctypes.c_int

    lib.webrtc_get_srtp_stats.argtypes = [ctypes.c_int, ctypes.c_void_p]
    lib.webrtc_get_srtp_stats.restype = ctypes.c_int

    lib.webrtc_close.argtypes = [ctypes.c_int]
    lib.webrtc_close.restype = None
    return lib


def test_vp8_roundtrip(so_path: str) -> dict:
    """Test 1: VP8 encoder round-trip via vp8_decode_frame AND ffmpeg/libvpx."""
    lib = load_lib(so_path)
    has_ffmpeg = shutil.which("ffmpeg") is not None
    results = {}

    for (w, h) in [(160, 120), (320, 240)]:
        src_buf = (ctypes.c_uint8 * (w * h * 4))()
        out_buf = (ctypes.c_uint8 * 131072)()
        frame_psnrs_asm = []
        frame_psnrs_ff = []
        frame_sizes = []

        for f in range(5):
            lib.vp8_enc_test_pattern(src_buf, w, h, f)
            vp8_len = lib.vp8_encode_keyframe(src_buf, w, h, out_buf, len(out_buf))
            assert vp8_len > 16, f"vp8_encode_keyframe failed: {vp8_len}"
            vp8_bytes = bytes(out_buf[:vp8_len])
            # Verify RFC 6386 keyframe start code 0x9D 0x01 0x2A
            assert vp8_bytes[3:6] == b"\x9d\x01\x2a", "Missing RFC 6386 keyframe start code"
            frame_sizes.append(vp8_len)

            # Decode with Assemblium's vp8_decode_frame
            img = ImageAsset()
            rc = lib.vp8_decode_frame(out_buf, vp8_len, ctypes.byref(img))
            assert rc == 0, f"vp8_decode_frame failed on {w}x{h} frame {f}: {rc}"
            assert img.width == w and img.height == h and img.valid == 1
            dec_bytes = ctypes.string_at(img.pixels, w * h * 4)
            lib.mem_free_pages(img.pixels, img.alloc_size)

            psnr_asm = calc_psnr_bgra(bytes(src_buf), dec_bytes)
            assert psnr_asm >= 30.0, f"PSNR(asm) too low on {w}x{h} frame {f}: {psnr_asm:.2f} dB"
            frame_psnrs_asm.append(psnr_asm)

            # Also verify standard ffmpeg/libvpx decode
            if has_ffmpeg:
                ivf = (
                    b"DKIF"
                    + struct.pack("<HH4sHHIIII", 0, 32, b"VP80", w, h, 30, 1, 1, 0)
                    + struct.pack("<IQ", vp8_len, 0)
                    + vp8_bytes
                )
                ivf_path = os.path.join(BUILD_TEST, f"rt_{w}x{h}_{f}.ivf")
                with open(ivf_path, "wb") as fp:
                    fp.write(ivf)
                ff = subprocess.run(
                    ["ffmpeg", "-v", "error", "-i", ivf_path, "-f", "rawvideo", "-pix_fmt", "bgra", "-"],
                    capture_output=True,
                    check=True,
                )
                assert len(ff.stdout) == w * h * 4
                psnr_ff = calc_psnr_bgra(bytes(src_buf), ff.stdout)
                assert psnr_ff >= 30.0, f"PSNR(ffmpeg) too low on {w}x{h} frame {f}: {psnr_ff:.2f} dB"
                frame_psnrs_ff.append(psnr_ff)

        results[f"{w}x{h}"] = (frame_psnrs_asm, frame_psnrs_ff, frame_sizes)
        print(
            f"[PASS] VP8 Round-Trip {w}x{h} (5 frames): "
            f"asm PSNR=[{', '.join(f'{x:.2f}' for x in frame_psnrs_asm)}] dB"
            + (
                f", ffmpeg PSNR=[{', '.join(f'{x:.2f}' for x in frame_psnrs_ff)}] dB"
                if frame_psnrs_ff
                else ""
            )
            + f", bytes={frame_sizes}"
        )
    return results


def _proc_a_sender(so_path: str, q_a2b: mp.Queue, q_b2a: mp.Queue, w: int, h: int, n_frames: int) -> None:
    """Process A: Offerer + VP8/SRTP Video Sender + Tampered Packet Injector."""
    lib = load_lib(so_path)
    peer = lib.webrtc_create_peer()
    assert peer >= 0, "Proc A: webrtc_create_peer failed"
    assert lib.webrtc_enable_video(peer, w, h) == 0, "Proc A: webrtc_enable_video failed"

    sdp_buf = ctypes.create_string_buffer(4096)
    sdp_len = lib.webrtc_create_offer(peer, sdp_buf, 4096)
    assert sdp_len > 0, "Proc A: webrtc_create_offer failed"
    offer_sdp = sdp_buf.raw[:sdp_len].decode("ascii")
    assert "m=video 9 UDP/TLS/RTP/SAVPF 96" in offer_sdp, f"Offer missing video m-line: {offer_sdp}"
    assert "a=rtpmap:96 VP8/90000" in offer_sdp, f"Offer missing VP8 rtpmap: {offer_sdp}"

    q_a2b.put(("offer", offer_sdp))
    tag, answer_sdp = q_b2a.get(timeout=10)
    assert tag == "answer"
    assert "m=video 9 UDP/TLS/RTP/SAVPF 96" in answer_sdp, f"Answer missing video m-line: {answer_sdp}"
    assert "a=rtpmap:96 VP8/90000" in answer_sdp, f"Answer missing VP8 rtpmap: {answer_sdp}"

    # Extract Peer B's loopback UDP port for the later tampered SRTP injection test
    m = re.search(r"a=candidate:\S+ 1 udp \d+ 127\.0\.0\.1 (\d+) typ host", answer_sdp)
    assert m is not None, f"Answer missing candidate: {answer_sdp}"
    peer_b_port = int(m.group(1))

    ans_bytes = answer_sdp.encode("ascii")
    assert lib.webrtc_set_remote_desc(peer, ans_bytes, len(ans_bytes)) == 0

    # Complete STUN/ICE + DTLS 1.3 + EXTRACTOR-dtls_srtp + SCTP handshake
    opened = False
    for _ in range(100):
        st = lib.webrtc_connect_step(peer, 25)
        assert st >= 0, f"Proc A: connect_step failed: {st}"
        if st == 1:
            opened = True
            break
    assert opened, "Proc A: handshake did not reach OPEN"

    stats = SrtpStats()
    assert lib.webrtc_get_srtp_stats(peer, ctypes.byref(stats)) == 0
    assert stats.srtp_active == 1, "Proc A: SRTP not active after DTLS handshake!"

    # Encode, SRTP-encrypt & transmit n_frames distinct animated frames
    src_buf = (ctypes.c_uint8 * (w * h * 4))()
    tx_bytes_list = []
    for f in range(n_frames):
        lib.vp8_enc_test_pattern(src_buf, w, h, f)
        sent = lib.webrtc_send_video_frame(peer, src_buf, w, h)
        assert sent > 0, f"Proc A: webrtc_send_video_frame failed on frame {f}: {sent}"
        tx_bytes_list.append(sent)
        q_a2b.put(("frame_sent", f))
        ack_tag, ack_f = q_b2a.get(timeout=10)
        assert ack_tag == "frame_ok" and ack_f == f

    # Tampered SRTP packet injection test: craft a syntactically valid RTP/VP8 packet
    # with random/flipped ciphertext & GCM tag and send directly to Peer B's UDP port!
    tampered_pkt = (
        struct.pack("!BBHII", 0x80, 0xE0, 9999, 999999, 0xDEADBEEF)
        + b"\x10" + os.urandom(64)  # tampered ciphertext + forged 16B GCM tag
    )
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.sendto(tampered_pkt, ("127.0.0.1", peer_b_port))
    q_a2b.put(("tamper_sent", len(tampered_pkt)))
    res_tag, res_ok = q_b2a.get(timeout=10)
    assert res_tag == "tamper_rejected" and res_ok is True

    assert lib.webrtc_get_srtp_stats(peer, ctypes.byref(stats)) == 0
    q_a2b.put(
        (
            "stats_a",
            {
                "tx_frames": stats.tx_frames,
                "tx_pkts": stats.tx_pkts,
                "last_vp8_bytes": stats.last_vp8_bytes,
                "srtp_active": stats.srtp_active,
                "tx_bytes": tx_bytes_list,
            },
        )
    )
    lib.webrtc_close(peer)


def _proc_b_receiver(so_path: str, q_a2b: mp.Queue, q_b2a: mp.Queue, w: int, h: int, n_frames: int) -> None:
    """Process B: Answerer + SRTP Decryptor/Verifier + VP8 Decoder."""
    lib = load_lib(so_path)
    peer = lib.webrtc_create_peer()
    assert peer >= 0, "Proc B: webrtc_create_peer failed"
    assert lib.webrtc_enable_video(peer, w, h) == 0, "Proc B: webrtc_enable_video failed"

    tag, offer_sdp = q_a2b.get(timeout=10)
    assert tag == "offer"
    off_bytes = offer_sdp.encode("ascii")
    assert lib.webrtc_set_remote_desc(peer, off_bytes, len(off_bytes)) == 0

    sdp_buf = ctypes.create_string_buffer(4096)
    sdp_len = lib.webrtc_create_answer(peer, sdp_buf, 4096)
    assert sdp_len > 0, "Proc B: webrtc_create_answer failed"
    answer_sdp = sdp_buf.raw[:sdp_len].decode("ascii")
    q_b2a.put(("answer", answer_sdp))

    # Complete STUN/ICE + DTLS 1.3 + EXTRACTOR-dtls_srtp + SCTP handshake
    opened = False
    for _ in range(100):
        st = lib.webrtc_connect_step(peer, 25)
        assert st >= 0, f"Proc B: connect_step failed: {st}"
        if st == 1:
            opened = True
            break
    assert opened, "Proc B: handshake did not reach OPEN"

    stats = SrtpStats()
    assert lib.webrtc_get_srtp_stats(peer, ctypes.byref(stats)) == 0
    assert stats.srtp_active == 1, "Proc B: SRTP not active after DTLS handshake!"

    ref_buf = (ctypes.c_uint8 * (w * h * 4))()
    psnrs = []
    prev_dec = None

    for f in range(n_frames):
        ftag, fidx = q_a2b.get(timeout=10)
        assert ftag == "frame_sent" and fidx == f

        img = ImageAsset()
        got = 0
        for _ in range(100):
            got = lib.webrtc_recv_video_frame(peer, ctypes.byref(img))
            assert got >= 0, f"Proc B: unexpected SRTP/VP8 error on valid frame {f}: {got}"
            if got == 1:
                break
            time.sleep(0.01)
        assert got == 1, f"Proc B: timed out waiting for frame {f}"
        assert img.width == w and img.height == h and img.valid == 1
        dec_bytes = ctypes.string_at(img.pixels, w * h * 4)
        lib.mem_free_pages(img.pixels, img.alloc_size)

        # Compute exact PSNR against reference frame f
        lib.vp8_enc_test_pattern(ref_buf, w, h, f)
        psnr = calc_psnr_bgra(bytes(ref_buf), dec_bytes)
        assert psnr >= 30.0, f"Proc B: frame {f} PSNR too low: {psnr:.2f} dB"
        if prev_dec is not None:
            assert dec_bytes != prev_dec, f"Proc B: frame {f} identical to previous frame!"
        prev_dec = dec_bytes
        psnrs.append(psnr)
        q_b2a.put(("frame_ok", f))

    # Receive tampered SRTP packet -> MUST fail closed!
    ttag, _ = q_a2b.get(timeout=10)
    assert ttag == "tamper_sent"
    img = ImageAsset()
    tamper_rc = 0
    for _ in range(50):
        tamper_rc = lib.webrtc_recv_video_frame(peer, ctypes.byref(img))
        if tamper_rc != 0:
            break
        time.sleep(0.01)
    assert tamper_rc == -1, f"SECURITY FAILURE: tampered SRTP packet not rejected! rc={tamper_rc}"

    assert lib.webrtc_get_srtp_stats(peer, ctypes.byref(stats)) == 0
    assert stats.rx_frames == n_frames, f"Tampered packet mutated rx_frames: {stats.rx_frames}"
    assert stats.srtp_auth_fail >= 1, f"Expected srtp_auth_fail >= 1, got {stats.srtp_auth_fail}"
    assert stats.srtp_auth_ok >= n_frames, f"Unexpected srtp_auth_ok: {stats.srtp_auth_ok}"
    q_b2a.put(("tamper_rejected", True))

    q_b2a.put(
        (
            "stats_b",
            {
                "rx_frames": stats.rx_frames,
                "rx_pkts": stats.rx_pkts,
                "srtp_auth_ok": stats.srtp_auth_ok,
                "srtp_auth_fail": stats.srtp_auth_fail,
                "last_vp8_bytes": stats.last_vp8_bytes,
                "srtp_active": stats.srtp_active,
                "psnrs": psnrs,
            },
        )
    )
    lib.webrtc_close(peer)


def test_two_process_srtp_video(so_path: str) -> tuple[dict, dict]:
    """Test 2: Live 2-process encrypted DTLS-SRTP + VP8 video call over loopback UDP."""
    ctx = mp.get_context("spawn")
    q_a2b = ctx.Queue()
    q_b2a = ctx.Queue()
    w, h, n_frames = 320, 240, 5

    pa = ctx.Process(target=_proc_a_sender, args=(so_path, q_a2b, q_b2a, w, h, n_frames))
    pb = ctx.Process(target=_proc_b_receiver, args=(so_path, q_a2b, q_b2a, w, h, n_frames))
    pa.start()
    pb.start()

    pa.join(timeout=20)
    pb.join(timeout=20)
    assert pa.exitcode == 0, f"Process A exited with {pa.exitcode}"
    assert pb.exitcode == 0, f"Process B exited with {pb.exitcode}"

    tag_a, stats_a = q_a2b.get(timeout=5)
    tag_b, stats_b = q_b2a.get(timeout=5)
    assert tag_a == "stats_a" and tag_b == "stats_b"
    assert stats_a["tx_frames"] == n_frames
    assert stats_b["rx_frames"] == n_frames
    assert stats_a["tx_pkts"] == stats_b["rx_pkts"] == stats_b["srtp_auth_ok"]
    assert stats_b["srtp_auth_fail"] == 1

    print(
        f"[PASS] 2-Process DTLS-SRTP + VP8 Video Call ({w}x{h}, {n_frames} frames): "
        f"TX={stats_a['tx_frames']}f/{stats_a['tx_pkts']}pkts, "
        f"RX={stats_b['rx_frames']}f/{stats_b['rx_pkts']}pkts, "
        f"auth_ok={stats_b['srtp_auth_ok']}, auth_fail={stats_b['srtp_auth_fail']} (tampered REJECTED), "
        f"PSNR=[{', '.join(f'{x:.2f}' for x in stats_b['psnrs'])}] dB"
    )
    return stats_a, stats_b


def test_datachannel_compat() -> None:
    """Test 3: Link updated webrtc.o + vp8_enc.o into temp Assemblium ELF & run test_webrtc.py."""
    rel_objs = []
    for root, _, files in os.walk(os.path.join(REPO_ROOT, "build", "rel")):
        for fn in files:
            if fn.endswith(".o"):
                p = os.path.join(root, fn)
                if os.path.basename(p) in ("webrtc.o", "vp8_enc.o") and os.path.basename(root) == "net":
                    continue
                rel_objs.append(p)
    rel_objs.sort()
    rel_objs.append(os.path.join(BUILD_TEST, "webrtc.o"))
    rel_objs.append(os.path.join(BUILD_TEST, "vp8_enc.o"))

    temp_bin = os.path.join(BUILD_TEST, "assemblium_webrtc_video")
    subprocess.check_call(
        [
            "ld",
            "--nostdlib",
            "-static",
            "-z", "noexecstack",
            "-z", "noseparate-code",
            "-z", "max-page-size=0x1000",
            "--gc-sections",
            "-o", temp_bin,
            *rel_objs,
        ],
        cwd=REPO_ROOT,
    )
    subprocess.check_call(
        [sys.executable, os.path.join(REPO_ROOT, "tests", "test_webrtc.py"), temp_bin],
        cwd=REPO_ROOT,
    )


def main() -> None:
    so_path, vp8_enc_sz, webrtc_sz, webrtc_delta = assemble_and_link()
    combined = vp8_enc_sz + webrtc_delta
    print(
        f"[SIZE] vp8_enc.o (.text+.rodata) = {vp8_enc_sz} B ({vp8_enc_sz/1024:.2f} KB), "
        f"webrtc.o = {webrtc_sz} B (delta = +{webrtc_delta} B / +{webrtc_delta/1024:.2f} KB), "
        f"combined = {combined} B ({combined/1024:.2f} KB <= 35.00 KB budget)"
    )
    assert combined <= SIZE_BUDGET_BYTES, (
        f"Size budget exceeded: {combined} B > {SIZE_BUDGET_BYTES} B"
    )

    test_vp8_roundtrip(so_path)
    test_two_process_srtp_video(so_path)
    test_datachannel_compat()
    print("[ALL PASS] Assemblium v0.8.0 WebRTC Live Video Call (VP8 + DTLS-SRTP AES-128-GCM)")


if __name__ == "__main__":
    main()
