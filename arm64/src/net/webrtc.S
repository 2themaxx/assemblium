// Translated from src/net/webrtc.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/webrtc.asm - Pure x86-64 NASM WebRTC DataChannel Engine
// Implements:
//   - Raw Linux UDP socket + ephemeral port discovery via getsockname(51)
//   - RFC 4566 / RFC 8841 SDP Offer/Answer generation & parsing
//   - RFC 5389 / RFC 8489 STUN Binding Request/Response + ICE connectivity checks
//     (USERNAME, PRIORITY, MESSAGE-INTEGRITY-SHA256, FINGERPRINT CRC-32 ^ 0x5354554E)
//   - DTLS 1.3 over UDP with X25519 ECDHE, HKDF-SHA256, AES-128-GCM record protection,
//     ephemeral self-signed DER X.509 certificate, and fail-closed SHA-256 fingerprint check
//   - RFC 4960 SCTP over DTLS (CRC32c Castagnoli, INIT/INIT_ACK/COOKIE_ECHO/COOKIE_ACK,
//     DATA, SACK) + RFC 8832 DCEP (DATA_CHANNEL_OPEN / DATA_CHANNEL_ACK)
// Zero C, zero libc, zero external libraries. System V AMD64 ABI.

// ============================================================================
// Constants & RtcPeer Struct Layout (16384 bytes per slot, 4 slots in .bss)
// ============================================================================

// Peer states (webrtc_get_state)

// STUN constants (RFC 5389 / RFC 8489)

// DTLS record content types

// DTLS handshake message types

// SCTP chunk types & WebRTC PPIDs

// RtcPeer offsets

// DTLS-SRTP / RTP / VP8 Video Constants & Per-Peer Control Struct (256B in .bss)

// ICE credentials & STUN (128..383)

// X25519 + DER Cert + SHA-256 Fingerprints (384..1023)

// DTLS Keys & Transcript (1024..1599)

// SCTP State (1600..1663)

// Buffers inside 16 KB RtcPeer slot

// ============================================================================
// Read-only data
// ============================================================================
.section .rodata, "a", %progbits
.balign 4

rtc_hex_lo:
    .ascii "0123456789abcdef"
rtc_hex_hi:
    .ascii "0123456789ABCDEF"

// SHA-256("")
rtc_sha256_empty:
    .byte 227, 176, 196, 66, 152, 252, 28, 20
    .byte 154, 251, 244, 200, 153, 111, 185, 36
    .byte 39, 174, 65, 228, 100, 155, 147, 76
    .byte 164, 149, 153, 27, 120, 82, 184, 85

rtc_zero32:
    .rept 32
    .byte 0
    .endr

// HKDF labels (RFC 8446 / RFC 9147)
rtc_lbl_derived:
    .ascii "derived"
rtc_lbl_c_hs:
    .ascii "c hs traffic"
rtc_lbl_s_hs:
    .ascii "s hs traffic"
rtc_lbl_c_ap:
    .ascii "c ap traffic"
rtc_lbl_s_ap:
    .ascii "s ap traffic"
rtc_lbl_key:
    .ascii "key"
rtc_lbl_iv:
    .ascii "iv"
rtc_lbl_finished:
    .ascii "finished"
rtc_lbl_exp_master:
    .ascii "exp master"
rtc_lbl_dtls_srtp:
    .ascii "EXTRACTOR-dtls_srtp"
rtc_lbl_exporter:
    .ascii "exporter"

// Default DataChannel label
rtc_default_label:
    .ascii "data"

// SDP template fragments
sdp_p1:
    .ascii "v=0"
    .byte 13, 10
    .ascii "o=- "
sdp_p2:
    .ascii " 2 IN IP4 127.0.0.1"
    .byte 13, 10
    .ascii "s=-"
    .byte 13, 10
    .ascii "t=0 0"
    .byte 13, 10
    .ascii "a=group:BUNDLE 0"
    .byte 13, 10
    .ascii "m=application "
sdp_p2_vid:
    .ascii " 2 IN IP4 127.0.0.1"
    .byte 13, 10
    .ascii "s=-"
    .byte 13, 10
    .ascii "t=0 0"
    .byte 13, 10
    .ascii "a=group:BUNDLE 0 1"
    .byte 13, 10
    .ascii "m=application "
sdp_p3:
    .ascii " UDP/DTLS/SCTP webrtc-datachannel"
    .byte 13, 10
    .ascii "c=IN IP4 127.0.0.1"
    .byte 13, 10
    .ascii "a=mid:0"
    .byte 13, 10
    .ascii "a=ice-ufrag:"
sdp_p4:
    .byte 13, 10
    .ascii "a=ice-pwd:"
sdp_p5:
    .byte 13, 10
    .ascii "a=fingerprint:sha-256 "
sdp_p6_off:
    .byte 13, 10
    .ascii "a=setup:actpass"
    .byte 13, 10
    .ascii "a=sctp-port:5000"
    .byte 13, 10
    .ascii "a=max-message-size:65536"
    .byte 13, 10
    .ascii "a=candidate:1 1 udp 2122260223 127.0.0.1 "
sdp_p6_ans:
    .byte 13, 10
    .ascii "a=setup:active"
    .byte 13, 10
    .ascii "a=sctp-port:5000"
    .byte 13, 10
    .ascii "a=max-message-size:65536"
    .byte 13, 10
    .ascii "a=candidate:1 1 udp 2122260223 127.0.0.1 "
sdp_p7:
    .ascii " typ host"
    .byte 13, 10
sdp_p8_vid:
    .ascii "m=video 9 UDP/TLS/RTP/SAVPF 96"
    .byte 13, 10
    .ascii "c=IN IP4 127.0.0.1"
    .byte 13, 10
    .ascii "a=mid:1"
    .byte 13, 10
    .ascii "a=rtpmap:96 VP8/90000"
    .byte 13, 10
    .ascii "a=sendrecv"
    .byte 13, 10

// SDP line prefixes for parser
sdp_k_ufrag:
    .ascii "a=ice-ufrag:"
sdp_k_pwd:
    .ascii "a=ice-pwd:"
sdp_k_fp:
    .ascii "a=fingerprint:sha-256 "
sdp_k_setup:
    .ascii "a=setup:"
sdp_k_sctp:
    .ascii "a=sctp-port:"
sdp_k_cand:
    .ascii "a=candidate:"
sdp_k_mapp:
    .ascii "m=application "
sdp_k_conn:
    .ascii "c=IN IP4 "
sdp_k_mvid:
    .ascii "m=video "
sdp_k_rtpmap96:
    .ascii "a=rtpmap:96 VP8"
sdp_v_actpass:
    .ascii "actpass"
sdp_v_active:
    .ascii "active"
sdp_v_passive:
    .ascii "passive"

// Self-signed DER X.509v3 certificate template parts (204 bytes total)
// Layout:
//   [0..3]    30 81 C9 (Outer SEQUENCE, len 201)
//   [3..6]    30 81 94 (TBSCertificate SEQUENCE, len 148)
//   [6..11]   A0 03 02 01 02 (v3)
//   [11..13]  02 08 (INTEGER serial, 8 bytes -> patched at offset 13..20)
//   [21..28]  30 05 06 03 2B 65 70 (sigAlg: Ed25519 OID 1.3.101.112)
//   [28..58]  Issuer DN: CN=Assemblium-WebRTC (30 bytes)
//   [58..90]  Validity: 250101000000Z..350101000000Z (32 bytes)
//   [90..120] Subject DN: CN=Assemblium-WebRTC (30 bytes)
//   [120..122] 30 2A (SPKI SEQUENCE, len 42)
//   [122..129] 30 05 06 03 2B 65 6E (AlgId: X25519 OID 1.3.101.110)
//   [129..132] 03 21 00 (BIT STRING, 33 bytes -> 32B X25519 pubkey at 132..163)
//   [164..171] 30 05 06 03 2B 65 70 (SignatureAlgorithm)
//   [171..174] 03 21 00 (BIT STRING signature -> 32B SHA256(TBS) at 174..205)
// Total length = 206 bytes; TBS = bytes [3..164) = 161 bytes (0xA1); Outer = 203 bytes (0xCB)!
// Let's verify exact byte lengths:
//   TBS content:
//     v3:        5 bytes (A0 03 02 01 02)
//     serial:   10 bytes (02 08 + 8 bytes)
//     sigAlg:    7 bytes (30 05 06 03 2B 65 70)
//     issuer:   30 bytes (30 1C 31 1A 30 18 06 03 55 04 03 0C 11 "Assemblium-WebRTC")
//     validity: 32 bytes (30 1E 17 0D "250101000000Z" 17 0D "350101000000Z")
//     subject:  30 bytes (same as issuer)
//     SPKI:     44 bytes (30 2A 30 05 06 03 2B 65 6E 03 21 00 + 32B pubkey)
//   TBS content sum = 5 + 10 + 7 + 30 + 32 + 30 + 44 = 158 bytes (0x9E)
//   TBS TLV = 3 + 158 = 161 bytes (30 81 9E ...)
//   Outer sigAlg: 7 bytes (30 05 06 03 2B 65 70)
//   Outer sigVal: 35 bytes (03 21 00 + 32B sig)
//   Outer content sum = 161 + 7 + 35 = 203 bytes (0xCB)
//   Total DER length = 3 + 203 = 206 bytes!
rtc_cert_prefix:
    .byte 48, 129, 203    // Outer SEQUENCE (203)
    .byte 48, 129, 158    // TBSCertificate SEQUENCE (158)
    .byte 160, 3, 2, 1, 2    // [0] version = v3
    .byte 2, 8    // serialNumber INTEGER (8 bytes follow)

rtc_cert_mid:
    .byte 48, 5, 6, 3, 43, 101, 112
// Issuer: CN=Assemblium-WebRTC (30 bytes)
    .byte 48, 28, 49, 26, 48, 24, 6, 3, 85, 4, 3, 12, 17
    .ascii "Assemblium-WebRTC"
// Validity (32 bytes)
    .byte 48, 30
    .byte 23, 13
    .ascii "250101000000Z"
    .byte 23, 13
    .ascii "350101000000Z"
// Subject: CN=Assemblium-WebRTC (30 bytes)
    .byte 48, 28, 49, 26, 48, 24, 6, 3, 85, 4, 3, 12, 17
    .ascii "Assemblium-WebRTC"
// SPKI header (12 bytes; 32-byte X25519 pubkey follows)
    .byte 48, 42, 48, 5, 6, 3, 43, 101, 110, 3, 33, 0

rtc_cert_sig_hdr:
    .byte 48, 5, 6, 3, 43, 101, 112
    .byte 3, 33, 0    // 32-byte signature follows

// ============================================================================
// BSS Storage (Zero bytes on disk)
// ============================================================================
.section .bss, "aw", %nobits
.balign 16
.balign 16
g_rtc_peers:
    .skip 65536
.balign 16
g_rtc_vid:
    .skip 1024
.balign 16
g_rtc_vid_asm:
    .skip 524288
.balign 16
g_rtc_vid_rdy:
    .skip 524288
.balign 16
g_rtc_vid_tx:
    .skip 131072
.balign 16
g_crc32c_table:
    .skip 1024
g_crc32c_inited:
    .skip 1

// ============================================================================
// Text Section - Public Exports
// ============================================================================
.section .text, "ax", %progbits
.balign 16

.global webrtc_create_peer
.global webrtc_create_offer
.global webrtc_create_answer
.global webrtc_set_remote_desc
.global webrtc_create_channel
.global webrtc_connect_step
.global webrtc_send
.global webrtc_recv
.global webrtc_get_state
.global webrtc_close
.global webrtc_enable_video
.global webrtc_send_video_frame
.global webrtc_recv_video_frame
.global webrtc_get_srtp_stats

// ============================================================================
// SECTION 1: Core Utilities (Peer lookup, getsockname, CRC32c, Hex, Cert, RXQ)
// ============================================================================

// Internal: rtc_get_peer(edi=peer_id) -> rax = peer_ptr or 0 if invalid/inactive
rtc_get_peer:
    cmp w0, #4    // cmp edi, RTC_MAX_PEERS
    b.hs rtc_get_peer.bad
    mov w8, w0
    lsl x8, x8, #14    // shl rax, RTC_PEER_SHIFT
    adrp x3, g_rtc_peers
    add x3, x3, :lo12:g_rtc_peers
    add x8, x8, x3
    ldr w14, [x8]    // cmp dword [rax + RTC_ACTIVE], 1
    cmp w14, #1
    b.ne rtc_get_peer.bad
    return
rtc_get_peer.bad:
    mov w8, #0
    return

// Internal: rtc_getsockname(rdi=fd, rsi=sa, rdx=len_ptr) -> rax
rtc_getsockname:
    b sys_getsockname

// Internal: rtc_sha256_snapshot(rdi=ctx112, rsi=out32)
rtc_sha256_snapshot:
    str x19, [x28, #-8]!
    sub x28, x28, #112    // sub rsp, SHA256_CTX_SIZE  ; 8 + 8 + 112 = 128 (16B aligned)
    mov x19, x1
    mov x1, x0
    mov x0, x28
    mov w2, #112    // mov edx, SHA256_CTX_SIZE
    call mem_copy
    mov x0, x28
    mov x1, x19
    call sha256_final
    add x28, x28, #112    // add rsp, SHA256_CTX_SIZE
    ldr x19, [x28], #8
    return

// Internal: rtc_crc32c(rdi=data, rsi=len) -> eax = RFC 4960 CRC32c (Castagnoli)
rtc_crc32c:
    adrp x4, g_crc32c_table
    add x4, x4, :lo12:g_crc32c_table
    adrp x16, g_crc32c_inited
    ldrb w14, [x16, :lo12:g_crc32c_inited]
    cbnz w14, rtc_crc32c.ready
    mov w3, #0
rtc_crc32c.init_t:
    mov w8, w3
    mov w2, #8
rtc_crc32c.init_b:
    ubfx w15, w8, #0, #1
    lsr w8, w8, #1
    negs wzr, w15
    b.hs rtc_crc32c.no_xor
    movz w13, #0x3b78    // Castagnoli reflected polynomial
    movk w13, #0x82f6, lsl #16
    eor w8, w8, w13
rtc_crc32c.no_xor:
    subs w2, w2, #1
    b.ne rtc_crc32c.init_b
    str w8, [x4, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #256
    b.lo rtc_crc32c.init_t
    mov w14, #1
    adrp x16, g_crc32c_inited
    strb w14, [x16, :lo12:g_crc32c_inited]
rtc_crc32c.ready:
    mov w8, #-1
    cbz x1, rtc_crc32c.done
rtc_crc32c.lp:
    ldrb w3, [x0]
    eor w14, w3, w8
    bfi x3, x14, #0, #8
    lsr w8, w8, #8
    ldr w15, [x4, x3, lsl #2]
    eor w8, w8, w15
    add x0, x0, #1
    subs x1, x1, #1
    b.ne rtc_crc32c.lp
rtc_crc32c.done:
    mvn w8, w8
    return

// Internal: rtc_ct_memeq(rdi=a, rsi=b, rdx=len) -> eax = 1 equal, 0 diff
rtc_ct_memeq:
    mov w8, #0
    cbz x2, rtc_ct_memeq.check
rtc_ct_memeq.lp:
    ldrb w14, [x0]
    bfi x3, x14, #0, #8
    ldrb w15, [x1]
    eor w14, w3, w15
    bfi x3, x14, #0, #8
    orr w14, w8, w3
    bfi x8, x14, #0, #8
    add x0, x0, #1
    add x1, x1, #1
    subs x2, x2, #1
    b.ne rtc_ct_memeq.lp
rtc_ct_memeq.check:
    tst w8, #0xff
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return

// Internal: rtc_hex_encode_lower(rdi=dst, rsi=src, rdx=src_len) -> writes 2*src_len bytes + NUL
rtc_hex_encode_lower:
    adrp x4, rtc_hex_lo
    add x4, x4, :lo12:rtc_hex_lo
    mov w3, #0
rtc_hex_encode_lower.lp:
    cmp x3, x2
    b.hs rtc_hex_encode_lower.done
    ldrb w8, [x1, x3]
    mov w5, w8
    lsr w5, w5, #4
    ldrb w14, [x4, x5]
    bfi x5, x14, #0, #8
    strb w5, [x0]
    and w8, w8, #0xf
    ldrb w14, [x4, x8]
    bfi x8, x14, #0, #8
    strb w8, [x0, #1]
    add x0, x0, #2
    add x3, x3, #1
    b rtc_hex_encode_lower.lp
rtc_hex_encode_lower.done:
    strb wzr, [x0]
    return

// Internal: rtc_hex_encode_fp(rdi=dst95, rsi=fp32) -> writes 95 bytes ("XX:XX:...:XX")
rtc_hex_encode_fp:
    adrp x4, rtc_hex_hi
    add x4, x4, :lo12:rtc_hex_hi
    mov w3, #0
rtc_hex_encode_fp.lp:
    ldrb w8, [x1, x3]
    mov w5, w8
    lsr w5, w5, #4
    ldrb w14, [x4, x5]
    bfi x5, x14, #0, #8
    strb w5, [x0]
    and w8, w8, #0xf
    ldrb w14, [x4, x8]
    bfi x8, x14, #0, #8
    strb w8, [x0, #1]
    add x0, x0, #2
    add w3, w3, #1
    cmp w3, #32
    b.hs rtc_hex_encode_fp.done
    mov w14, #58
    strb w14, [x0]
    add x0, x0, #1
    b rtc_hex_encode_fp.lp
rtc_hex_encode_fp.done:
    return

// Internal: rtc_hex_nibble(dil=ch) -> eax = 0..15 or -1
rtc_hex_nibble:
    and w8, w0, #0xff
    and w14, w8, #0xff
    cmp w14, #48
    b.lo rtc_hex_nibble.bad
    and w14, w8, #0xff
    cmp w14, #57
    b.ls rtc_hex_nibble.dig
    and w14, w8, #0xff
    cmp w14, #97
    b.lo rtc_hex_nibble.chk_up
    and w14, w8, #0xff
    cmp w14, #102
    b.hi rtc_hex_nibble.bad
    sub w8, w8, #87
    return
rtc_hex_nibble.chk_up:
    and w14, w8, #0xff
    cmp w14, #65
    b.lo rtc_hex_nibble.bad
    and w14, w8, #0xff
    cmp w14, #70
    b.hi rtc_hex_nibble.bad
    sub w8, w8, #55
    return
rtc_hex_nibble.dig:
    sub w8, w8, #48
    return
rtc_hex_nibble.bad:
    mov w8, #-1
    return

// Internal: rtc_parse_fp(rdi=str, rsi=len, rdx=out32) -> eax = 0 ok, -1 err
rtc_parse_fp:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // str
    mov x21, x1    // len
    mov x22, x2    // out32
    mov w23, #0    // byte index 0..31
    mov w3, #0    // str offset
rtc_parse_fp.lp:
    cmp w23, #32
    b.eq rtc_parse_fp.ok
// Skip ':' or spaces
rtc_parse_fp.skip:
    cmp x3, x21
    b.hs rtc_parse_fp.fail
    ldrb w8, [x19, x3]
    and w14, w8, #0xff
    cmp w14, #58
    b.eq rtc_parse_fp.skip_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.eq rtc_parse_fp.skip_inc
    b rtc_parse_fp.got_hi
rtc_parse_fp.skip_inc:
    add x3, x3, #1
    b rtc_parse_fp.skip
rtc_parse_fp.got_hi:
    add x8, x3, #1
    cmp x8, x21
    b.hs rtc_parse_fp.fail
    ldrb w14, [x19, x3]
    bfi x0, x14, #0, #8
    str x3, [x28, #-8]!
    call rtc_hex_nibble
    ldr x3, [x28], #8
    cmp w8, #0
    b.mi rtc_parse_fp.fail
    lsl w8, w8, #4
    str x8, [x28, #-8]!
    add x16, x19, x3
    ldrb w14, [x16, #1]
    bfi x0, x14, #0, #8
    str x3, [x28, #-8]!
    call rtc_hex_nibble
    ldp x3, x4, [x28], #16
    cmp w8, #0
    b.mi rtc_parse_fp.fail
    orr w8, w8, w4
    strb w8, [x22, x23]
    add w23, w23, #1
    add x3, x3, #2
    b rtc_parse_fp.lp
rtc_parse_fp.ok:
    mov w8, #0
    b rtc_parse_fp.ret
rtc_parse_fp.fail:
    mov w8, #-1
rtc_parse_fp.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_parse_ipv4(rdi=str, rsi=len, rdx=out_net32) -> eax = 0 ok, -1 err
rtc_parse_ipv4:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w4, #0    // octet index 0..3
    mov w5, #0    // result (little-endian = network byte order for 4 bytes)
    mov w3, #0    // pos
rtc_parse_ipv4.oct_lp:
    cmp x3, x21
    b.hs rtc_parse_ipv4.fail
    mov w8, #0    // val
    mov w2, #0    // digit_count
rtc_parse_ipv4.dig_lp:
    cmp x3, x21
    b.hs rtc_parse_ipv4.dig_end
    ldrb w9, [x19, x3]
    sub w9, w9, #48
    cmp w9, #9
    b.hi rtc_parse_ipv4.dig_end
    mov w13, #10
    mul w8, w8, w13
    add w8, w8, w9
    cmp w8, #255
    b.hi rtc_parse_ipv4.fail
    add w2, w2, #1
    add x3, x3, #1
    b rtc_parse_ipv4.dig_lp
rtc_parse_ipv4.dig_end:
    cbz w2, rtc_parse_ipv4.fail
// Store octet at [r13 + r8]
    strb w8, [x22, x4]
    add w4, w4, #1
    cmp w4, #4
    b.eq rtc_parse_ipv4.done
    cmp x3, x21
    b.hs rtc_parse_ipv4.fail
    ldrb w14, [x19, x3]
    cmp w14, #46
    b.ne rtc_parse_ipv4.fail
    add x3, x3, #1
    b rtc_parse_ipv4.oct_lp
rtc_parse_ipv4.done:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
rtc_parse_ipv4.fail:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_build_self_signed_cert(rdi=peer)
// Builds 206-byte DER X.509v3 certificate embedding random serial + X25519 pubkey,
// and computes SHA-256 fingerprint into RTC_LOCAL_FP.
rtc_build_self_signed_cert:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #24    // [0..7] serial8, 16B aligned (8+16+24=48)
    mov x19, x0    // peer

// Generate 8-byte positive random serial number
    mov x0, x28
    mov w1, #8
    mov w2, #0
    call sys_getrandom
    ldrb w14, [x28]
    and w14, w14, #0xffffff7f
    strb w14, [x28]
    ldrb w14, [x28]
    orr w14, w14, #0x1
    strb w14, [x28]

    add x21, x19, #584    // lea r12, [rbx + RTC_LOCAL_CERT]
// 1. Prefix (13B)
    mov x0, x21
    adrp x1, rtc_cert_prefix
    add x1, x1, :lo12:rtc_cert_prefix
    mov w2, #13    // mov edx, RTC_CERT_PRE_LEN
    call mem_copy
// 2. Serial (8B) at +13
    add x0, x21, #13
    mov x1, x28
    mov w2, #8
    call mem_copy
// 3. Mid (111B) at +21
    add x0, x21, #21
    adrp x1, rtc_cert_mid
    add x1, x1, :lo12:rtc_cert_mid
    mov w2, #111    // mov edx, RTC_CERT_MID_LEN
    call mem_copy
// 4. Local X25519 pubkey (32B) at +132
    add x0, x21, #132
    add x1, x19, #416    // lea rsi, [rbx + RTC_LOCAL_PUB]
    mov w2, #32
    call mem_copy
// 5. Sig header (10B) at +164
    add x0, x21, #164
    adrp x1, rtc_cert_sig_hdr
    add x1, x1, :lo12:rtc_cert_sig_hdr
    mov w2, #10    // mov edx, RTC_CERT_SIG_HDR_LEN
    call mem_copy
// 6. Signature = SHA-256(TBS bytes [3..164), len 161) at +174
    add x0, x21, #3
    mov w1, #161
    add x2, x21, #174
    call sha256_oneshot

    mov w14, #206    // mov dword [rbx + RTC_LOCAL_CERT_LEN], RTC_CERT_TOTAL_LEN
    str w14, [x19, #580]

// 7. Compute SHA-256 fingerprint of complete DER cert
    mov x0, x21
    mov w1, #206    // mov esi, RTC_CERT_TOTAL_LEN
    add x2, x19, #512    // lea rdx, [rbx + RTC_LOCAL_FP]
    call sha256_oneshot

    add x28, x28, #24
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_rxq_push(rdi=peer, rsi=data, edx=len)
rtc_rxq_push:
    ldr w14, [x0, #3208]    // cmp dword [rdi + RTC_RXQ_CNT], RTC_RXQ_CAP
    cmp w14, #4
    b.hs rtc_rxq_push.full
    cmp w2, #2048    // cmp edx, RTC_RXQ_MSG_MAX
    b.ls rtc_rxq_push.len_ok
    mov w2, #2048    // mov edx, RTC_RXQ_MSG_MAX
rtc_rxq_push.len_ok:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, w2
    ldr w8, [x19, #3204]    // mov eax, [rbx + RTC_RXQ_TAIL]
    add x16, x19, x8, lsl #2    // mov [rbx + RTC_RXQ_LENS + rax*4], r12d
    str w21, [x16, #3212]
    lsl x8, x8, #11    // * 2048
    add x0, x19, x8    // lea rdi, [rbx + RTC_RXQ_DATA + rax]
    add x0, x0, #3232
    mov w2, w21
    call mem_copy
    ldr w8, [x19, #3204]    // mov eax, [rbx + RTC_RXQ_TAIL]
    add w8, w8, #1
    and w8, w8, #0x3    // and eax, (RTC_RXQ_CAP - 1)
    str w8, [x19, #3204]    // mov [rbx + RTC_RXQ_TAIL], eax
    ldr w14, [x19, #3208]    // inc dword [rbx + RTC_RXQ_CNT]
    add w14, w14, #1
    str w14, [x19, #3208]
    ldp x21, x19, [x28], #16
rtc_rxq_push.full:
    return

// Internal: rtc_rxq_pop(rdi=peer, rsi=out_buf, edx=cap) -> rax = bytes copied (0 if empty)
rtc_rxq_pop:
    // cmp dword [rdi + RTC_RXQ_CNT], 0
    ldr w14, [x0, #3208]
    cbz w14, rtc_rxq_pop.empty
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    ldr w8, [x19, #3200]    // mov eax, [rbx + RTC_RXQ_HEAD]
    add x16, x19, x8, lsl #2    // mov r12d, [rbx + RTC_RXQ_LENS + rax*4]
    ldr w21, [x16, #3212]
    cmp w21, w2
    b.ls rtc_rxq_pop.cap_ok
    mov w21, w2
rtc_rxq_pop.cap_ok:
    lsl x8, x8, #11
    add x3, x19, x8    // lea rcx, [rbx + RTC_RXQ_DATA + rax]
    add x3, x3, #3232
    mov x0, x1
    mov x1, x3
    mov w2, w21
    call mem_copy
    ldr w8, [x19, #3200]    // mov eax, [rbx + RTC_RXQ_HEAD]
    add w8, w8, #1
    and w8, w8, #0x3    // and eax, (RTC_RXQ_CAP - 1)
    str w8, [x19, #3200]    // mov [rbx + RTC_RXQ_HEAD], eax
    ldr w14, [x19, #3208]    // dec dword [rbx + RTC_RXQ_CNT]
    sub w14, w14, #1
    str w14, [x19, #3208]
    mov w8, w21
    ldp x21, x19, [x28], #16
    return
rtc_rxq_pop.empty:
    mov w8, #0
    return

// ============================================================================
// SECTION 2: SDP Generation & Parsing (RFC 4566 / RFC 8841)
// ============================================================================

// Internal helper: append (rsi=src, rdx=len) to dst [r12 + r14] checking cap r13
rtc_buf_append:
    add x8, x23, x2
    cmp x8, x22
    b.hi rtc_buf_append.trunc
    str x2, [x28, #-8]!
    add x0, x21, x23
    call mem_copy
    ldr x2, [x28], #8
    add x23, x23, x2
    mov w8, #0
    return
rtc_buf_append.trunc:
    mov w8, #-1
    return

// Internal: rtc_format_sdp(rdi=peer, rsi=sdp_out, edx=sdp_cap, ecx=is_offer) -> rax = sdp_len or -1
rtc_format_sdp:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #136    // [0..31] num_buf, [32..127] fp_str (96B); 8+48+136=192 (16B aligned)

    mov x19, x0    // peer
    mov x21, x1    // sdp_out
    mov w22, w2    // sdp_cap
    mov w24, w3    // is_offer
    mov w23, #0    // out_len

    cbz x22, rtc_format_sdp.fail

// p1: "v=0\r\no=- "
    adrp x1, sdp_p1
    add x1, x1, :lo12:sdp_p1
    mov w2, #9    // mov edx, SDP_P1_LEN
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// session id decimal
    ldr x0, [x19, #296]    // mov rdi, [rbx + RTC_SESS_ID]
    mov x1, x28
    call u64_to_dec
    mov x1, x28
    mov x2, x8
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// p2 (BUNDLE 0 1 if video enabled, else BUNDLE 0)
    // cmp dword [rbx + RTC_VIDEO_EN], 0
    ldr w14, [x19, #116]
    cbnz w14, rtc_format_sdp.use_p2_vid
    adrp x1, sdp_p2
    add x1, x1, :lo12:sdp_p2
    mov w2, #65    // mov edx, SDP_P2_LEN
    b rtc_format_sdp.app_p2
rtc_format_sdp.use_p2_vid:
    adrp x1, sdp_p2_vid
    add x1, x1, :lo12:sdp_p2_vid
    mov w2, #67    // mov edx, SDP_P2_VID_LEN
rtc_format_sdp.app_p2:
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// local UDP port decimal
    ldr w0, [x19, #60]    // mov edi, [rbx + RTC_LOCAL_PORT]
    mov x1, x28
    call u64_to_dec
    mov x1, x28
    mov x2, x8
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// p3
    adrp x1, sdp_p3
    add x1, x1, :lo12:sdp_p3
    mov w2, #76    // mov edx, SDP_P3_LEN
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// local_ufrag (8 chars)
    add x1, x19, #128    // lea rsi, [rbx + RTC_LOCAL_UFRAG]
    mov w2, #8
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// p4
    adrp x1, sdp_p4
    add x1, x1, :lo12:sdp_p4
    mov w2, #12    // mov edx, SDP_P4_LEN
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// local_pwd (24 chars)
    add x1, x19, #144    // lea rsi, [rbx + RTC_LOCAL_PWD]
    mov w2, #24
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// p5
    adrp x1, sdp_p5
    add x1, x1, :lo12:sdp_p5
    mov w2, #24    // mov edx, SDP_P5_LEN
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// SHA-256 fingerprint (95 bytes: XX:XX:...:XX)
    add x0, x28, #32
    add x1, x19, #512    // lea rsi, [rbx + RTC_LOCAL_FP]
    call rtc_hex_encode_fp
    add x1, x28, #32
    mov w2, #95
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// p6 (offer=actpass, answer=active)
    cbz w24, rtc_format_sdp.use_ans
    adrp x1, sdp_p6_off
    add x1, x1, :lo12:sdp_p6_off
    mov w2, #104    // mov edx, SDP_P6_OFF_LEN
    b rtc_format_sdp.app_p6
rtc_format_sdp.use_ans:
    adrp x1, sdp_p6_ans
    add x1, x1, :lo12:sdp_p6_ans
    mov w2, #103    // mov edx, SDP_P6_ANS_LEN
rtc_format_sdp.app_p6:
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// candidate port decimal
    ldr w0, [x19, #60]    // mov edi, [rbx + RTC_LOCAL_PORT]
    mov x1, x28
    call u64_to_dec
    mov x1, x28
    mov x2, x8
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// p7: " typ host\r\n"
    adrp x1, sdp_p7
    add x1, x1, :lo12:sdp_p7
    mov w2, #11    // mov edx, SDP_P7_LEN
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

// Append m=video 9 UDP/TLS/RTP/SAVPF 96 + a=rtpmap:96 VP8/90000 when video is enabled
    // cmp dword [rbx + RTC_VIDEO_EN], 0
    ldr w14, [x19, #116]
    cbz w14, rtc_format_sdp.sdp_nul
    adrp x1, sdp_p8_vid
    add x1, x1, :lo12:sdp_p8_vid
    mov w2, #96    // mov edx, SDP_P8_VID_LEN
    call rtc_buf_append
    cmp w8, #0
    b.mi rtc_format_sdp.fail

rtc_format_sdp.sdp_nul:
// NUL-terminate if room
    cmp x23, x22
    b.hs rtc_format_sdp.ret_len
    strb wzr, [x21, x23]
rtc_format_sdp.ret_len:
    mov x8, x23
    b rtc_format_sdp.done
rtc_format_sdp.fail:
    mov x8, #-1
rtc_format_sdp.done:
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// ============================================================================
// SECTION 3: STUN / ICE (RFC 5389 / RFC 8489)
// ============================================================================

// Internal: rtc_stun_append_mi_fp(rdi=pkt, esi=body_len_so_far, rdx=pwd, ecx=pwd_len) -> eax = total_pkt_len
// Appends MESSAGE-INTEGRITY-SHA256 (0x001C, 36B) and FINGERPRINT (0x8028, 8B).
rtc_stun_append_mi_fp:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #8    // 8+32+8 = 48 (16B aligned)
    mov x19, x0    // pkt
    mov w21, w1    // body_len (excluding 20B STUN hdr)
    mov x22, x2    // pwd
    mov w23, w3    // pwd_len

// 1. MESSAGE-INTEGRITY-SHA256 (type=0x001C, len=32, total=36B)
    add w8, w21, #36
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x19, #2]    // header msg_len includes MI-SHA256

    add w8, w21, #20    // length hashed = 20 + body_len
    mov x0, x22    // key = pwd
    mov w1, w23    // key_len
    mov x2, x19    // data = pkt
    mov w3, w8    // data_len
    add x4, x19, x8    // out32 directly into attribute value
    add x4, x4, #4
    str x8, [x28, #-8]!
    call hmac_sha256
    ldr x8, [x28], #8
    mov w14, #7168    // be16(0x001C)
    strh w14, [x19, x8]
    mov w14, #8192    // be16(32)
    add x16, x19, x8
    strh w14, [x16, #2]
    add w21, w21, #36

// 2. FINGERPRINT (type=0x8028, len=4, total=8B)
    add w8, w21, #8
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x19, #2]    // header msg_len includes FINGERPRINT

    add w1, w21, #20    // total bytes before FINGERPRINT
    mov x0, x19
    str x1, [x28, #-8]!
    call crc32_compute
    ldr x1, [x28], #8
    movz w13, #0x554e    // xor eax, STUN_FP_XOR
    movk w13, #0x5354, lsl #16
    eor w8, w8, w13
    rev w8, w8
    mov w14, #10368    // be16(0x8028)
    strh w14, [x19, x1]
    mov w14, #1024    // be16(4)
    add x16, x19, x1
    strh w14, [x16, #2]
    add x16, x19, x1
    str w8, [x16, #4]
    add w21, w21, #8

    add w8, w21, #20
    add x28, x28, #8
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_send_stun_request(rdi=peer)
rtc_send_stun_request:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // peer
    add x21, x19, #8192    // lea r12, [rbx + RTC_TX_BUF]
    add x21, x21, #3232

// STUN Header (20B)
    mov w14, #256    // be16(0x0001) Binding Request
    strh w14, [x21]
    strh wzr, [x21, #2]    // length filled later
    movz w8, #0xa442    // mov eax, STUN_MAGIC_COOKIE
    movk w8, #0x2112, lsl #16
    rev w8, w8
    str w8, [x21, #4]
    add x0, x21, #8
    add x1, x19, #280    // lea rsi, [rbx + RTC_STUN_TXID]
    mov w2, #12
    call mem_copy

    mov w22, #20    // write offset

// Attribute 1: USERNAME (0x0006) = "<remote_ufrag>:<local_ufrag>"
    mov w14, #1536    // be16(0x0006)
    strh w14, [x21, x22]
    ldr w8, [x19, #208]    // mov eax, [rbx + RTC_REMOTE_UFRAG_LEN]
    add w8, w8, #9    // remote_ufrag + ':' + 8-byte local_ufrag
    mov w3, w8
    rev16 w14, w3
    bfi x3, x14, #0, #16
    add x16, x21, x22
    strh w3, [x16, #2]
    add w22, w22, #4
// Copy remote_ufrag
    str x8, [x28, #-8]!
    add x0, x21, x22
    add x1, x19, #176    // lea rsi, [rbx + RTC_REMOTE_UFRAG]
    ldr w2, [x19, #208]    // mov edx, [rbx + RTC_REMOTE_UFRAG_LEN]
    call mem_copy
    ldr w8, [x19, #208]    // mov eax, [rbx + RTC_REMOTE_UFRAG_LEN]
    add w22, w22, w8
    mov w14, #58
    strb w14, [x21, x22]
    add w22, w22, #1
    add x0, x21, x22
    add x1, x19, #128    // lea rsi, [rbx + RTC_LOCAL_UFRAG]
    mov w2, #8
    call mem_copy
    add w22, w22, #8
    ldr x8, [x28], #8
// Pad to 4-byte boundary
    mov w3, w8
    neg w3, w3
    and w3, w3, #0x3
rtc_send_stun_request.pad_u:
    cbz w3, rtc_send_stun_request.pad_u_done
    strb wzr, [x21, x22]
    add w22, w22, #1
    sub w3, w3, #1
    b rtc_send_stun_request.pad_u
rtc_send_stun_request.pad_u_done:

// Attribute 2: PRIORITY (0x0024, len=4, val=0x6E7F1EFF)
    mov w14, #9216    // be16(0x0024)
    strh w14, [x21, x22]
    mov w14, #1024    // be16(4)
    add x16, x21, x22
    strh w14, [x16, #2]
    movz w14, #0x7f6e    // be32(0x6E7F1EFF)
    movk w14, #0xff1e, lsl #16
    add x16, x21, x22
    str w14, [x16, #4]
    add w22, w22, #8

// Append MESSAGE-INTEGRITY-SHA256 (key = remote_pwd) + FINGERPRINT
    mov x0, x21
    sub w1, w22, #20
    add x2, x19, #212    // lea rdx, [rbx + RTC_REMOTE_PWD]
    ldr w3, [x19, #276]    // mov ecx, [rbx + RTC_REMOTE_PWD_LEN]
    call rtc_stun_append_mi_fp
    mov w22, w8

// Send UDP datagram to RTC_REMOTE_SA
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    mov x1, x21
    mov w2, w22
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto

    // cmp dword [rbx + RTC_ICE_STAGE], 0
    ldr w14, [x19, #24]
    cbnz w14, rtc_send_stun_request.done
    mov w14, #1    // mov dword [rbx + RTC_ICE_STAGE], 1
    str w14, [x19, #24]
rtc_send_stun_request.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_handle_stun(rdi=peer, rsi=pkt, edx=pkt_len, rcx=src_sa)
rtc_handle_stun:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40    // [0..31] expected_mi32, [32] src_sa (8+48+40=96, 16B aligned)

    mov x19, x0    // peer
    mov x21, x1    // pkt
    mov w22, w2    // pkt_len
    str x3, [x28, #32]    // src_sa

    cmp w22, #20
    b.lo rtc_handle_stun.done
// Verify magic cookie 0x2112A442
    ldr w8, [x21, #4]
    rev w8, w8
    movz w13, #0xa442    // cmp eax, STUN_MAGIC_COOKIE
    movk w13, #0x2112, lsl #16
    cmp w8, w13
    b.ne rtc_handle_stun.done

// Verify header length <= pkt_len - 20
    ldrh w23, [x21, #2]
    rev16 w14, w23
    bfi x23, x14, #0, #16
    add w8, w23, #20
    cmp w8, w22
    b.hi rtc_handle_stun.done
    mov w22, w8    // exact STUN message length

// Verify FINGERPRINT attribute if present at tail (last 8 bytes: 0x8028 0x0004 <fp>)
    cmp w22, #28
    b.lo rtc_handle_stun.fp_ok
    add x16, x21, x22
    ldrh w14, [x16, #-8]
    mov w13, #10368
    cmp w14, w13
    b.ne rtc_handle_stun.fp_ok
    add x16, x21, x22
    ldrh w14, [x16, #-6]
    cmp w14, #1024
    b.ne rtc_handle_stun.fp_ok
    mov x0, x21
    sub w1, w22, #8
    call crc32_compute
    movz w13, #0x554e    // xor eax, STUN_FP_XOR
    movk w13, #0x5354, lsl #16
    eor w8, w8, w13
    rev w8, w8
    add x16, x21, x22
    ldr w15, [x16, #-4]
    cmp w8, w15
    b.ne rtc_handle_stun.done    // bad STUN FINGERPRINT -> drop!
rtc_handle_stun.fp_ok:

// Check STUN message type
    ldrh w24, [x21]
    rev16 w14, w24
    bfi x24, x14, #0, #16
    cmp w24, #1    // cmp r15d, STUN_BIND_REQ
    b.eq rtc_handle_stun.on_req
    cmp w24, #257    // cmp r15d, STUN_BIND_RESP
    b.eq rtc_handle_stun.on_resp
    b rtc_handle_stun.done

rtc_handle_stun.on_req:
// Optional MI-SHA256 check using local_pwd (if located right before FINGERPRINT)
    cmp w22, #64
    b.lo rtc_handle_stun.req_send_resp
    add x16, x21, x22
    ldrh w14, [x16, #-44]
    mov w13, #7168
    cmp w14, w13
    b.ne rtc_handle_stun.req_send_resp
    add x16, x21, x22
    ldrh w14, [x16, #-42]
    cmp w14, #8192
    b.ne rtc_handle_stun.req_send_resp
// Temporarily set msg_len to exclude FINGERPRINT (len - 8)
    ldrh w8, [x21, #2]
    str x8, [x28, #-8]!
    sub w3, w23, #8
    rev16 w14, w3
    bfi x3, x14, #0, #16
    strh w3, [x21, #2]
    add x0, x19, #144    // lea rdi, [rbx + RTC_LOCAL_PWD]
    mov w1, #24
    mov x2, x21
    sub w3, w22, #44
    mov x4, x28
    add x4, x4, #8    // [rsp_orig + 0]
    call hmac_sha256
    ldr x8, [x28], #8
    strh w8, [x21, #2]
    mov x0, x28
    add x1, x21, x22
    sub x1, x1, #40
    mov w2, #32
    call rtc_ct_memeq
    cbz w8, rtc_handle_stun.done    // bad MI-SHA256 -> drop!

rtc_handle_stun.req_send_resp:
    mov w14, #1    // mov dword [rbx + RTC_ICE_GOT_REQ], 1
    str w14, [x19, #28]
// Build STUN Binding Success Response (0x0101) in RTC_TX_BUF
    add x20, x19, #8192    // lea rbp, [rbx + RTC_TX_BUF]
    add x20, x20, #3232
    mov w14, #257    // be16(0x0101)
    strh w14, [x20]
    strh wzr, [x20, #2]
    movz w8, #0xa442    // mov eax, STUN_MAGIC_COOKIE
    movk w8, #0x2112, lsl #16
    rev w8, w8
    str w8, [x20, #4]
// Echo 12-byte Transaction ID from request
    add x0, x20, #8
    add x1, x21, #8
    mov w2, #12
    call mem_copy

// Attribute 1: XOR-MAPPED-ADDRESS (0x0020, len=8)
    mov w14, #8192    // be16(0x0020)
    strh w14, [x20, #20]
    mov w14, #2048    // be16(8)
    strh w14, [x20, #22]
    strb wzr, [x20, #24]
    mov w14, #1    // IPv4
    strb w14, [x20, #25]
    ldr x3, [x28, #32]    // src_sa
    ldrh w8, [x3, #2]    // sin_port (BE)
    mov w13, #4641    // XOR be16(0x2112)
    eor w8, w8, w13
    strh w8, [x20, #26]
    ldr w8, [x3, #4]    // sin_addr (BE)
    movz w2, #0xa442    // mov edx, STUN_MAGIC_COOKIE
    movk w2, #0x2112, lsl #16
    rev w2, w2
    eor w8, w8, w2
    str w8, [x20, #28]

// Append MESSAGE-INTEGRITY-SHA256 (key = local_pwd) + FINGERPRINT
    mov x0, x20
    mov w1, #12    // XOR-MAPPED-ADDRESS TLV size
    add x2, x19, #144    // lea rdx, [rbx + RTC_LOCAL_PWD]
    mov w3, #24
    call rtc_stun_append_mi_fp
    mov w2, w8

    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    mov x1, x20
    mov w3, #0
    ldr x4, [x28, #32]
    mov w5, #16
    call sys_sendto
    b rtc_handle_stun.done

rtc_handle_stun.on_resp:
// Verify 12-byte Transaction ID matches our outgoing STUN request
    add x0, x21, #8
    add x1, x19, #280    // lea rsi, [rbx + RTC_STUN_TXID]
    mov w2, #12
    call rtc_ct_memeq
    cbz w8, rtc_handle_stun.done

// Verify MI-SHA256 using remote_pwd if present
    cmp w22, #64
    b.lo rtc_handle_stun.resp_ok
    add x16, x21, x22
    ldrh w14, [x16, #-44]
    mov w13, #7168
    cmp w14, w13
    b.ne rtc_handle_stun.resp_ok
    add x16, x21, x22
    ldrh w14, [x16, #-42]
    cmp w14, #8192
    b.ne rtc_handle_stun.resp_ok
    ldrh w8, [x21, #2]
    str x8, [x28, #-8]!
    sub w3, w23, #8
    rev16 w14, w3
    bfi x3, x14, #0, #16
    strh w3, [x21, #2]
    add x0, x19, #212    // lea rdi, [rbx + RTC_REMOTE_PWD]
    ldr w1, [x19, #276]    // mov esi, [rbx + RTC_REMOTE_PWD_LEN]
    mov x2, x21
    sub w3, w22, #44
    mov x4, x28
    add x4, x4, #8
    call hmac_sha256
    ldr x8, [x28], #8
    strh w8, [x21, #2]
    mov x0, x28
    add x1, x21, x22
    sub x1, x1, #40
    mov w2, #32
    call rtc_ct_memeq
    cbz w8, rtc_handle_stun.done

rtc_handle_stun.resp_ok:
    mov w14, #1    // mov dword [rbx + RTC_ICE_GOT_RESP], 1
    str w14, [x19, #32]
    mov w14, #2    // mov dword [rbx + RTC_ICE_STAGE], 2
    str w14, [x19, #24]
    str xzr, [x19, #88]    // mov qword [rbx + RTC_LAST_TX_US], 0  ; trigger immediate DTLS start!

rtc_handle_stun.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// ============================================================================
// SECTION 4: DTLS 1.3 Key Schedule, Record Protection & Handshake
// ============================================================================

// Internal: rtc_dtls_build_nonce(rdi=out12, rsi=iv12, edx=epoch, rcx=seq48)
rtc_dtls_build_nonce:
    ldr x8, [x1]
    str x8, [x0]
    ldr w8, [x1, #8]
    str w8, [x0, #8]
// XOR be16(epoch) at bytes 4..5
    mov w8, w2
    rev16 w14, w8
    bfi x8, x14, #0, #16
    ldrh w14, [x0, #4]
    eor w14, w14, w8
    strh w14, [x0, #4]
// XOR be48(seq48) at bytes 6..11
    mov x8, x3
    rev x8, x8    // top 6 bytes of rax are be48(seq) in bytes 2..7
    lsr x8, x8, #16    // low 6 bytes of rax are be48(seq)
    ldr w14, [x0, #6]
    eor w14, w14, w8
    str w14, [x0, #6]
    lsr x8, x8, #32
    ldrh w14, [x0, #10]
    eor w14, w14, w8
    strh w14, [x0, #10]
    return

// Internal: rtc_dtls_derive_hs_keys(rdi=peer, rsi=th_ch_sh32)
rtc_dtls_derive_hs_keys:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #88    // [0..31] early, [32..63] derived, [64..79] align (8+16+88=112)
    mov x19, x0
    mov x21, x1    // th_ch_sh32

// early_secret = HKDF-Extract(0, zero32)
    mov w0, #0
    mov w1, #0
    adrp x2, rtc_zero32
    add x2, x2, :lo12:rtc_zero32
    mov w3, #32
    mov x4, x28
    call hkdf_extract

// derived = HKDF-Expand-Label(early, "derived", SHA256(""), 32)
    mov x0, x28
    adrp x1, rtc_lbl_derived
    add x1, x1, :lo12:rtc_lbl_derived
    mov w2, #7
    adrp x3, rtc_sha256_empty
    add x3, x3, :lo12:rtc_sha256_empty
    mov w4, #32
    add x5, x28, #32
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// hs_secret = HKDF-Extract(derived, shared_secret)
    add x0, x28, #32
    mov w1, #32
    add x2, x19, #480    // lea rdx, [rbx + RTC_SHARED_SECRET]
    mov w3, #32
    add x4, x19, #1024    // lea r8, [rbx + RTC_HS_SECRET]
    call hkdf_extract

// c_hs_secret = HKDF-Expand-Label(hs_secret, "c hs traffic", th, 32)
    add x0, x19, #1024    // lea rdi, [rbx + RTC_HS_SECRET]
    adrp x1, rtc_lbl_c_hs
    add x1, x1, :lo12:rtc_lbl_c_hs
    mov w2, #12
    mov x3, x21
    mov w4, #32
    add x5, x19, #1056    // lea r9, [rbx + RTC_C_HS_SECRET]
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// s_hs_secret = HKDF-Expand-Label(hs_secret, "s hs traffic", th, 32)
    add x0, x19, #1024    // lea rdi, [rbx + RTC_HS_SECRET]
    adrp x1, rtc_lbl_s_hs
    add x1, x1, :lo12:rtc_lbl_s_hs
    mov w2, #12
    mov x3, x21
    mov w4, #32
    add x5, x19, #1088    // lea r9, [rbx + RTC_S_HS_SECRET]
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// c_hs_key (16) & c_hs_iv (12)
    add x0, x19, #1056    // lea rdi, [rbx + RTC_C_HS_SECRET]
    adrp x1, rtc_lbl_key
    add x1, x1, :lo12:rtc_lbl_key
    mov w2, #3
    mov w3, #0
    mov w4, #0
    add x5, x19, #1216    // lea r9, [rbx + RTC_C_HS_KEY]
    sub x28, x28, #16
    mov x14, #16
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x19, #1056    // lea rdi, [rbx + RTC_C_HS_SECRET]
    adrp x1, rtc_lbl_iv
    add x1, x1, :lo12:rtc_lbl_iv
    mov w2, #2
    mov w3, #0
    mov w4, #0
    add x5, x19, #1232    // lea r9, [rbx + RTC_C_HS_IV]
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// s_hs_key (16) & s_hs_iv (12)
    add x0, x19, #1088    // lea rdi, [rbx + RTC_S_HS_SECRET]
    adrp x1, rtc_lbl_key
    add x1, x1, :lo12:rtc_lbl_key
    mov w2, #3
    mov w3, #0
    mov w4, #0
    add x5, x19, #1248    // lea r9, [rbx + RTC_S_HS_KEY]
    sub x28, x28, #16
    mov x14, #16
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x19, #1088    // lea rdi, [rbx + RTC_S_HS_SECRET]
    adrp x1, rtc_lbl_iv
    add x1, x1, :lo12:rtc_lbl_iv
    mov w2, #2
    mov w3, #0
    mov w4, #0
    add x5, x19, #1264    // lea r9, [rbx + RTC_S_HS_IV]
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x28, x28, #88
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_dtls_derive_app_keys(rdi=peer, rsi=th_sfin32)
rtc_dtls_derive_app_keys:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #40    // [0..31] derived2, 8+16+40=64 (16B aligned)
    mov x19, x0
    mov x21, x1

// derived2 = HKDF-Expand-Label(hs_secret, "derived", SHA256(""), 32)
    add x0, x19, #1024    // lea rdi, [rbx + RTC_HS_SECRET]
    adrp x1, rtc_lbl_derived
    add x1, x1, :lo12:rtc_lbl_derived
    mov w2, #7
    adrp x3, rtc_sha256_empty
    add x3, x3, :lo12:rtc_sha256_empty
    mov w4, #32
    mov x5, x28
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// master_secret = HKDF-Extract(derived2, zero32)
    mov x0, x28
    mov w1, #32
    adrp x2, rtc_zero32
    add x2, x2, :lo12:rtc_zero32
    mov w3, #32
    add x4, x19, #1120    // lea r8, [rbx + RTC_MASTER_SECRET]
    call hkdf_extract

// c_ap_secret & s_ap_secret
    add x0, x19, #1120    // lea rdi, [rbx + RTC_MASTER_SECRET]
    adrp x1, rtc_lbl_c_ap
    add x1, x1, :lo12:rtc_lbl_c_ap
    mov w2, #12
    mov x3, x21
    mov w4, #32
    add x5, x19, #1152    // lea r9, [rbx + RTC_C_AP_SECRET]
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x19, #1120    // lea rdi, [rbx + RTC_MASTER_SECRET]
    adrp x1, rtc_lbl_s_ap
    add x1, x1, :lo12:rtc_lbl_s_ap
    mov w2, #12
    mov x3, x21
    mov w4, #32
    add x5, x19, #1184    // lea r9, [rbx + RTC_S_AP_SECRET]
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// c_ap_key/iv & s_ap_key/iv
    add x0, x19, #1152    // lea rdi, [rbx + RTC_C_AP_SECRET]
    adrp x1, rtc_lbl_key
    add x1, x1, :lo12:rtc_lbl_key
    mov w2, #3
    mov w3, #0
    mov w4, #0
    add x5, x19, #1280    // lea r9, [rbx + RTC_C_AP_KEY]
    sub x28, x28, #16
    mov x14, #16
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x19, #1152    // lea rdi, [rbx + RTC_C_AP_SECRET]
    adrp x1, rtc_lbl_iv
    add x1, x1, :lo12:rtc_lbl_iv
    mov w2, #2
    mov w3, #0
    mov w4, #0
    add x5, x19, #1296    // lea r9, [rbx + RTC_C_AP_IV]
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x19, #1184    // lea rdi, [rbx + RTC_S_AP_SECRET]
    adrp x1, rtc_lbl_key
    add x1, x1, :lo12:rtc_lbl_key
    mov w2, #3
    mov w3, #0
    mov w4, #0
    add x5, x19, #1312    // lea r9, [rbx + RTC_S_AP_KEY]
    sub x28, x28, #16
    mov x14, #16
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x19, #1184    // lea rdi, [rbx + RTC_S_AP_SECRET]
    adrp x1, rtc_lbl_iv
    add x1, x1, :lo12:rtc_lbl_iv
    mov w2, #2
    mov w3, #0
    mov w4, #0
    add x5, x19, #1328    // lea r9, [rbx + RTC_S_AP_IV]
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// Derive DTLS-SRTP session keys via RFC 5705 / RFC 8446 exporter ("EXTRACTOR-dtls_srtp")
    mov x0, x19
    mov x1, x21
    call rtc_dtls_derive_srtp_keys

    add x28, x28, #40
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_dtls_wrap_record(rdi=out, sil=ct, edx=epoch, rcx=seq48, r8=pt, r9d=pt_len,
//                                [rsp+8]=key16, [rsp+16]=iv12) -> rax = total_rec_len
rtc_dtls_wrap_record:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [0..11] nonce12; 8+48+24=80 (16B aligned)

    mov x19, x0    // out
    mov w21, w2    // epoch
    mov x22, x3    // seq48
    mov x23, x4    // pt
    mov w24, w5    // pt_len

// Write 13-byte DTLS record header
    strb w1, [x19]    // content_type
    mov w14, #254    // DTLS 1.2/1.3 legacy version
    strb w14, [x19, #1]
    mov w14, #253
    strb w14, [x19, #2]
    mov w8, w21
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x19, #3]    // epoch BE
// Write 48-bit sequence number BE at bytes 5..10
    mov x8, x22
    rev x8, x8
    lsr x8, x8, #16
    str w8, [x19, #5]
    lsr x8, x8, #32
    strh w8, [x19, #9]

    cbnz w21, rtc_dtls_wrap_record.enc_rec

// Epoch 0: plaintext
    mov w8, w24
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x19, #11]
    add x0, x19, #13
    mov x1, x23
    mov w2, w24
    call mem_copy
    add w8, w24, #13
    b rtc_dtls_wrap_record.done

rtc_dtls_wrap_record.enc_rec:
// Epoch > 0: AES-128-GCM with 13B header as AAD
    add w8, w24, #16
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x19, #11]

    mov x0, x28    // nonce12
    ldr x1, [x20, #24]    // iv12
    mov w2, w21    // epoch
    mov x3, x22    // seq48
    call rtc_dtls_build_nonce

    ldr x0, [x20, #16]    // key16
    mov x1, x28    // nonce12
    mov x2, x19    // aad = 13B header
    mov w3, #13
    mov x4, x23    // pt
    mov w5, w24    // pt_len
    add x8, x19, #13    // ct_out
    add x9, x19, x24    // tag16_out
    add x9, x9, #13
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call aes128_gcm_encrypt
    add x28, x28, #16

    add w8, w24, #29    // 13 + pt_len + 16
rtc_dtls_wrap_record.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: rtc_dtls_unwrap_record(rdi=rec, esi=rec_len, rdx=key16, rcx=iv12, r8=pt_out) -> rax = pt_len or -1
rtc_dtls_unwrap_record:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [0..11] nonce12, [16] saved pt_len (5 pushes+ret=48, +32=80, 16B aligned)

    mov x19, x0    // rec
    mov w21, w1    // rec_len
    mov x22, x2    // key16
    mov x23, x3    // iv12
    mov x24, x4    // pt_out

    cmp w21, #13
    b.lo rtc_dtls_unwrap_record.fail
    ldrh w8, [x19, #11]
    rev16 w14, w8    // frag_len
    bfi x8, x14, #0, #16
    add w3, w8, #13
    cmp w3, w21
    b.hi rtc_dtls_unwrap_record.fail

    ldrh w2, [x19, #3]
    rev16 w14, w2    // epoch
    bfi x2, x14, #0, #16
    cbnz w2, rtc_dtls_unwrap_record.dec_rec

// Epoch 0: plaintext copy
    str x8, [x28, #16]
    mov x0, x24
    add x1, x19, #13
    mov w2, w8
    call mem_copy
    ldr x8, [x28, #16]
    b rtc_dtls_unwrap_record.done

rtc_dtls_unwrap_record.dec_rec:
    cmp w8, #16
    b.lo rtc_dtls_unwrap_record.fail
    sub w8, w8, #16    // pt_len
    str x8, [x28, #16]    // save pt_len

// Extract 48-bit sequence number BE from bytes 5..10
    ldr w3, [x19, #5]
    rev w3, w3
    ldrh w4, [x19, #9]
    rev16 w14, w4
    bfi x4, x14, #0, #16
    lsl x3, x3, #16
    orr x3, x3, x4    // rcx = seq48

// Build nonce12 at [rsp]
    mov x0, x28
    mov x1, x23
// edx already has epoch
    call rtc_dtls_build_nonce

    ldr x8, [x28, #16]    // pt_len
    mov x0, x22    // key16
    mov x1, x28    // nonce12
    mov x2, x19    // aad = 13B header
    mov w3, #13
    add x4, x19, #13    // ct
    mov w5, w8    // ct_len = pt_len
    add x9, x19, x8    // tag16_in
    add x9, x9, #13
    sub x28, x28, #16
    str x24, [x28]    // pt_out
    str x9, [x28, #8]    // tag16_in
    call aes128_gcm_decrypt
    add x28, x28, #16
    cmp x8, #0
    b.mi rtc_dtls_unwrap_record.fail
    ldr x8, [x28, #16]
    b rtc_dtls_unwrap_record.done

rtc_dtls_unwrap_record.fail:
    mov x8, #-1
rtc_dtls_unwrap_record.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_dtls_send_alert(rdi=peer, sil=level, dl=desc)
rtc_dtls_send_alert:
    str x19, [x28, #-8]!
    sub x28, x28, #32    // 15-byte alert record (1 push+ret=16, +32=48, 16B aligned)
    mov x19, x0
    mov w14, #21    // mov byte [rsp + 0], DTLS_CT_ALERT
    strb w14, [x28]
    mov w14, #254
    strb w14, [x28, #1]
    mov w14, #253
    strb w14, [x28, #2]
    strh wzr, [x28, #3]    // epoch 0
    str wzr, [x28, #5]
    strh wzr, [x28, #9]
    mov w14, #512    // be16(2)
    strh w14, [x28, #11]
    strb w1, [x28, #13]    // level (2=fatal)
    strb w2, [x28, #14]    // desc (42=bad_certificate)
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    mov x1, x28
    mov w2, #15
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    add x28, x28, #32
    ldr x19, [x28], #8
    return

// Internal: rtc_write_hs_hdr(rdi=buf, sil=msg_type, edx=body_len, cx=msg_seq)
rtc_write_hs_hdr:
    strb w1, [x0]
    mov w8, w2
    rev w8, w8
    lsr w8, w8, #8    // 24-bit BE in low 3 bytes
    strb w8, [x0, #1]
    ubfx w14, w8, #8, #8
    strb w14, [x0, #2]
    lsr w8, w8, #16
    strb w8, [x0, #3]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    strh w3, [x0, #4]
    strb wzr, [x0, #6]    // frag_off = 0
    strb wzr, [x0, #7]
    strb wzr, [x0, #8]
    mov w8, w2
    rev w8, w8
    lsr w8, w8, #8
    strb w8, [x0, #9]
    ubfx w14, w8, #8, #8
    strb w14, [x0, #10]
    lsr w8, w8, #16
    strb w8, [x0, #11]
    return

// Internal: rtc_dtls_build_cert_msg(rdi=peer, rsi=dst, edx=msg_seq) -> eax = total hs msg len
rtc_dtls_build_cert_msg:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov w22, w2

// Body layout: req_ctx_len(1)=0, list_len(3)=cert_len+5, cert_len(3), cert_der, ext_len(2)=0
    ldr w8, [x19, #580]    // mov eax, [rbx + RTC_LOCAL_CERT_LEN]
    add w2, w8, #9    // total body len = 1 + 3 + 3 + cert_len + 2
    mov x0, x21
    mov w14, #11    // mov sil, DTLS_HT_CERTIFICATE
    bfi x1, x14, #0, #8
    mov w3, w22
    call rtc_write_hs_hdr

    ldr w8, [x19, #580]    // mov eax, [rbx + RTC_LOCAL_CERT_LEN]
    strb wzr, [x21, #12]    // cert_request_context_len = 0
    add w3, w8, #5    // cert_list_len = 3 + cert_len + 2
    mov w2, w3
    rev w2, w2
    lsr w2, w2, #8
    strb w2, [x21, #13]
    lsr w2, w2, #8
    strb w2, [x21, #14]
    lsr w2, w2, #8
    strb w2, [x21, #15]
    mov w2, w8    // cert_len
    rev w2, w2
    lsr w2, w2, #8
    strb w2, [x21, #16]
    lsr w2, w2, #8
    strb w2, [x21, #17]
    lsr w2, w2, #8
    strb w2, [x21, #18]

    add x0, x21, #19
    add x1, x19, #584    // lea rsi, [rbx + RTC_LOCAL_CERT]
    mov w2, w8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    add x16, x21, x8    // cert extensions_len = 0
    strh wzr, [x16, #19]
    add w8, w8, #21    // 12 + 9 + cert_len
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_dtls_verify_peer_cert(rdi=peer, rsi=hs_msg, edx=hs_len) -> eax = 0 ok, -1 mismatch
// Parses DTLS Certificate message, computes SHA-256(peer_cert_der), compares strictly vs RTC_REMOTE_FP.
rtc_dtls_verify_peer_cert:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #40    // [0..31] actual_fp; 8+16+40=64 (16B aligned)
    mov x19, x0
    mov x21, x1

    cmp w2, #21
    b.lo rtc_dtls_verify_peer_cert.bad
    ldrb w14, [x21]    // cmp byte [r12 + 0], DTLS_HT_CERTIFICATE
    cmp w14, #11
    b.ne rtc_dtls_verify_peer_cert.bad

// Extract 24-bit BE cert_len at offset 16..18
    ldrb w8, [x21, #16]
    lsl w8, w8, #16
    ldrb w3, [x21, #17]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldrb w3, [x21, #18]
    orr w8, w8, w3    // eax = peer_cert_len

    cbz w8, rtc_dtls_verify_peer_cert.bad
    add w3, w8, #19
    cmp w3, w2
    b.hi rtc_dtls_verify_peer_cert.bad

// Compute actual_fp[32] = SHA-256(peer_cert_der, peer_cert_len)
    add x0, x21, #19
    mov w1, w8
    mov x2, x28
    call sha256_oneshot

// Constant-time comparison against remote SDP SHA-256 fingerprint!
    mov x0, x28
    add x1, x19, #544    // lea rsi, [rbx + RTC_REMOTE_FP]
    mov w2, #32
    call rtc_ct_memeq
    cbz w8, rtc_dtls_verify_peer_cert.mismatch

    mov w14, #1    // mov dword [rbx + RTC_FP_VERIFIED], 1
    str w14, [x19, #48]
    mov w8, #0
    b rtc_dtls_verify_peer_cert.done

rtc_dtls_verify_peer_cert.mismatch:
    mov x0, x19
    mov w14, #2    // fatal alert
    bfi x1, x14, #0, #8
    mov w14, #42    // bad_certificate
    bfi x2, x14, #0, #8
    call rtc_dtls_send_alert
rtc_dtls_verify_peer_cert.bad:
    mov w14, #3    // mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    str w14, [x19, #4]
    mov w14, #-1    // mov dword [rbx + RTC_ERR_CODE], -1
    str w14, [x19, #84]
    mov w8, #-1
rtc_dtls_verify_peer_cert.done:
    add x28, x28, #40
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_dtls_send_flight1(rdi=peer) - Client sends ClientHello
rtc_dtls_send_flight1:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #136    // [0..119] ClientHello hs msg (2 pushes+ret=24, +136=160, 16B aligned)
    mov x19, x0

// Generate 32-byte client_random
    add x0, x19, #1520    // lea rdi, [rbx + RTC_CLIENT_RAND]
    mov w1, #32
    mov w2, #0
    call sys_getrandom

// Build ClientHello body (97 bytes) at [rsp+12]:
//   [0..1]   0xFE, 0xFD (legacy_version)
//   [2..33]  client_random[32]
//   [34]     0 (session_id_len)
//   [35]     0 (cookie_len)
//   [36..41] 0x00, 0x04, 0x13, 0x01, 0x13, 0x03 (cipher suites)
//   [42..43] 0x01, 0x00 (compression)
//   [44..45] 0x00, 0x33 (extensions_len = 51)
//   [46..52] 0x00, 0x2B, 0x00, 0x03, 0x02, 0xFE, 0xFC (supported_versions: DTLS 1.3)
//   [53..96] 0x00, 0x33, 0x00, 0x28, 0x00, 0x26, 0x00, 0x1D, 0x00, 0x20 + local_pub[32] (key_share 44B)
//   Total body = 97 bytes; Total HS msg = 12 + 97 = 109 bytes
    mov x0, x28
    mov w14, #1    // mov sil, DTLS_HT_CLIENT_HELLO
    bfi x1, x14, #0, #8
    mov w2, #97
    mov w3, #0    // msg_seq = 0
    call rtc_write_hs_hdr

    mov w14, #254
    strb w14, [x28, #12]
    mov w14, #253
    strb w14, [x28, #13]
    add x0, x28, #14
    add x1, x19, #1520    // lea rsi, [rbx + RTC_CLIENT_RAND]
    mov w2, #32
    call mem_copy
    strb wzr, [x28, #46]    // session_id_len
    strb wzr, [x28, #47]    // cookie_len
    mov w14, #1024    // cipher_suites len = 4
    strh w14, [x28, #48]
    mov w14, #275    // TLS_AES_128_GCM_SHA256
    strh w14, [x28, #50]
    mov w14, #787    // TLS_CHACHA20_POLY1305_SHA256
    strh w14, [x28, #52]
    mov w14, #1    // comp len
    strb w14, [x28, #54]
    strb wzr, [x28, #55]    // null comp
    mov w14, #13056    // ext_len = 51
    strh w14, [x28, #56]
// supported_versions (7B)
    mov w14, #11008
    strh w14, [x28, #58]
    mov w14, #768
    strh w14, [x28, #60]
    mov w14, #2
    strb w14, [x28, #62]
    mov w14, #254
    strb w14, [x28, #63]
    mov w14, #252
    strb w14, [x28, #64]
// key_share (44B)
    mov w14, #13056    // ext type 0x0033
    strh w14, [x28, #65]
    mov w14, #10240    // ext len = 40
    strh w14, [x28, #67]
    mov w14, #9728    // client_shares len = 38
    strh w14, [x28, #69]
    mov w14, #7424    // group x25519 (0x001D)
    strh w14, [x28, #71]
    mov w14, #8192    // key_exchange len = 32
    strh w14, [x28, #73]
    add x0, x28, #75
    add x1, x19, #416    // lea rsi, [rbx + RTC_LOCAL_PUB]
    mov w2, #32
    call mem_copy

// Initialize SHA-256 transcript and hash ClientHello (109 bytes)
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    call sha256_init
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, #109
    call sha256_update

// Wrap into epoch=0 DTLS record inside RTC_FLIGHT_BUF
    add x0, x19, #1664    // lea rdi, [rbx + RTC_FLIGHT_BUF]
    mov w14, #22    // mov sil, DTLS_CT_HANDSHAKE
    bfi x1, x14, #0, #8
    mov w2, #0    // epoch 0
    ldr x3, [x19, #1344]    // mov rcx, [rbx + RTC_TX_SEQ_E0]
    ldr x14, [x19, #1344]    // inc qword [rbx + RTC_TX_SEQ_E0]
    add x14, x14, #1
    str x14, [x19, #1344]
    mov x4, x28
    mov w5, #109
    sub x28, x28, #16
    str xzr, [x28]
    str xzr, [x28, #8]
    call rtc_dtls_wrap_record
    add x28, x28, #16
    str w8, [x19, #1512]    // mov [rbx + RTC_FLIGHT_LEN], eax

// Send Flight 1 UDP datagram
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov w2, w8
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto

    mov w14, #1    // mov dword [rbx + RTC_DTLS_STAGE], 1
    str w14, [x19, #36]
    call sys_now_us
    str x8, [x19, #88]    // mov [rbx + RTC_LAST_TX_US], rax

    add x28, x28, #136
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_dtls_handle_flight1(rdi=peer, rsi=ch_msg, edx=ch_len) -> eax = 0 ok, -1 err
// Server receives ClientHello, builds & sends Flight 2 (SH + encrypted SCert + encrypted SFin).
rtc_dtls_handle_flight1:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #424    // [0..319] scratch hs msg, [320..351] th/hash, [352..383] fin_key, [384..415] verify_data
// Align check: 6 pushes = 48 + 8 = 56; + 424 = 480 (16B aligned!)

    mov x19, x0
    mov x21, x1    // ch_msg
    mov w22, w2    // ch_len

    cmp w22, #107
    b.lo rtc_dtls_handle_flight1.fail
    ldrb w14, [x21]    // cmp byte [r12 + 0], DTLS_HT_CLIENT_HELLO
    cmp w14, #1
    b.ne rtc_dtls_handle_flight1.fail
// Verify x25519 key_share at offset 71 (0x001D, len 0x0020)
    ldrh w14, [x21, #71]
    mov w13, #7424
    cmp w14, w13
    b.ne rtc_dtls_handle_flight1.fail
    ldrh w14, [x21, #73]
    cmp w14, #8192
    b.ne rtc_dtls_handle_flight1.fail

// Copy peer_pub[32] & compute X25519 shared secret
    add x0, x19, #448    // lea rdi, [rbx + RTC_PEER_PUB]
    add x1, x21, #75
    mov w2, #32
    call mem_copy

    add x0, x19, #480    // lea rdi, [rbx + RTC_SHARED_SECRET]
    add x1, x19, #384    // lea rsi, [rbx + RTC_LOCAL_PRIV]
    add x2, x19, #448    // lea rdx, [rbx + RTC_PEER_PUB]
    call x25519_scalarmult

// Reject all-zero shared secret
    add x0, x19, #480    // lea rdi, [rbx + RTC_SHARED_SECRET]
    adrp x1, rtc_zero32
    add x1, x1, :lo12:rtc_zero32
    mov w2, #32
    call rtc_ct_memeq
    cbnz w8, rtc_dtls_handle_flight1.fail

// Init transcript & hash ClientHello
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    call sha256_init
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x21
    mov w2, w22
    call sha256_update

// Generate 32-byte server_random
    add x0, x19, #1552    // lea rdi, [rbx + RTC_SERVER_RAND]
    mov w1, #32
    mov w2, #0
    call sys_getrandom

// Build ServerHello (body=89B, total=101B) in [rsp+0..100]:
//   [12..13] 0xFE, 0xFD
//   [14..45] server_random[32]
//   [46]     0 (session_id_len)
//   [47..48] 0x13, 0x01 (TLS_AES_128_GCM_SHA256)
//   [49]     0 (comp)
//   [50..51] 0x00, 0x2F (ext_len = 47)
//   [52..57] 0x00, 0x2B, 0x00, 0x02, 0xFE, 0xFC (supported_versions 6B)
//   [58..99] 0x00, 0x33, 0x00, 0x24, 0x00, 0x1D, 0x00, 0x20 + local_pub[32] (key_share 40B -> wait: 6+40=46=0x2E, total=98)
// Let's verify: 12+2+32+1+2+1+2 + 6 + 40 = 98 bytes! Body = 86 bytes!
    mov x0, x28
    mov w14, #2    // mov sil, DTLS_HT_SERVER_HELLO
    bfi x1, x14, #0, #8
    mov w2, #86
    mov w3, #0    // msg_seq = 0
    call rtc_write_hs_hdr

    mov w14, #254
    strb w14, [x28, #12]
    mov w14, #253
    strb w14, [x28, #13]
    add x0, x28, #14
    add x1, x19, #1552    // lea rsi, [rbx + RTC_SERVER_RAND]
    mov w2, #32
    call mem_copy
    strb wzr, [x28, #46]    // session_id_len
    mov w14, #275    // TLS_AES_128_GCM_SHA256
    strh w14, [x28, #47]
    strb wzr, [x28, #49]    // comp
    mov w14, #11776    // ext_len = 46 (6 + 40)
    strh w14, [x28, #50]
// supported_versions (6B)
    mov w14, #11008
    strh w14, [x28, #52]
    mov w14, #512
    strh w14, [x28, #54]
    mov w14, #254
    strb w14, [x28, #56]
    mov w14, #252
    strb w14, [x28, #57]
// key_share (40B)
    mov w14, #13056
    strh w14, [x28, #58]
    mov w14, #9216    // len = 36
    strh w14, [x28, #60]
    mov w14, #7424    // x25519
    strh w14, [x28, #62]
    mov w14, #8192    // 32B
    strh w14, [x28, #64]
    add x0, x28, #66
    add x1, x19, #416    // lea rsi, [rbx + RTC_LOCAL_PUB]
    mov w2, #32
    call mem_copy

// Hash ServerHello (98B), snapshot TH2, derive HS keys
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, #98
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x28, #320
    call rtc_sha256_snapshot

    mov x0, x19
    add x1, x28, #320
    call rtc_dtls_derive_hs_keys

// Pack Flight 2 into RTC_FLIGHT_BUF (r14 = write offset)
    mov w23, #0
// Record 1: ServerHello (epoch=0)
    add x0, x19, #1664    // lea rdi, [rbx + RTC_FLIGHT_BUF]
    mov w14, #22    // mov sil, DTLS_CT_HANDSHAKE
    bfi x1, x14, #0, #8
    mov w2, #0
    ldr x3, [x19, #1344]    // mov rcx, [rbx + RTC_TX_SEQ_E0]
    ldr x14, [x19, #1344]    // inc qword [rbx + RTC_TX_SEQ_E0]
    add x14, x14, #1
    str x14, [x19, #1344]
    mov x4, x28
    mov w5, #98
    sub x28, x28, #16
    str xzr, [x28]
    str xzr, [x28, #8]
    call rtc_dtls_wrap_record
    add x28, x28, #16
    add w23, w23, w8

// Record 2: Server Certificate (epoch=1, encrypted with s_hs_key/iv)
    mov x0, x19
    mov x1, x28
    mov w2, #1    // msg_seq = 1
    call rtc_dtls_build_cert_msg
    mov w24, w8    // cert_msg_len (227)

// Hash Server Certificate, snapshot TH3
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, w24
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x28, #320    // TH3
    call rtc_sha256_snapshot

    add x0, x19, x23    // lea rdi, [rbx + RTC_FLIGHT_BUF + r14]
    add x0, x0, #1664
    mov w14, #22    // mov sil, DTLS_CT_HANDSHAKE
    bfi x1, x14, #0, #8
    mov w2, #1
    ldr x3, [x19, #1352]    // mov rcx, [rbx + RTC_TX_SEQ_E1]
    ldr x14, [x19, #1352]    // inc qword [rbx + RTC_TX_SEQ_E1]
    add x14, x14, #1
    str x14, [x19, #1352]
    mov x4, x28
    mov w5, w24
    add x8, x19, #1248    // lea rax, [rbx + RTC_S_HS_KEY]
    add x9, x19, #1264    // lea r10, [rbx + RTC_S_HS_IV]
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call rtc_dtls_wrap_record
    add x28, x28, #16
    add w23, w23, w8

// Record 3: Server Finished (msg_type=20, body=32B, total=44B)
    add x0, x19, #1088    // lea rdi, [rbx + RTC_S_HS_SECRET]
    adrp x1, rtc_lbl_finished
    add x1, x1, :lo12:rtc_lbl_finished
    mov w2, #8
    mov w3, #0
    mov w4, #0
    add x5, x28, #352    // s_fin_key
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x28, #352    // key = s_fin_key
    mov w1, #32
    add x2, x28, #320    // data = TH3
    mov w3, #32
    add x4, x28, #12    // verify_data directly into Finished body
    call hmac_sha256

    mov x0, x28
    mov w14, #20    // mov sil, DTLS_HT_FINISHED
    bfi x1, x14, #0, #8
    mov w2, #32
    mov w3, #2    // msg_seq = 2
    call rtc_write_hs_hdr

// Hash Server Finished (44B), snapshot TH4 into RTC_TH_AFTER_SFIN
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, #44
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x19, #1480    // lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_sha256_snapshot

    add x0, x19, x23    // lea rdi, [rbx + RTC_FLIGHT_BUF + r14]
    add x0, x0, #1664
    mov w14, #22    // mov sil, DTLS_CT_HANDSHAKE
    bfi x1, x14, #0, #8
    mov w2, #1
    ldr x3, [x19, #1352]    // mov rcx, [rbx + RTC_TX_SEQ_E1]
    ldr x14, [x19, #1352]    // inc qword [rbx + RTC_TX_SEQ_E1]
    add x14, x14, #1
    str x14, [x19, #1352]
    mov x4, x28
    mov w5, #44
    add x8, x19, #1248    // lea rax, [rbx + RTC_S_HS_KEY]
    add x9, x19, #1264    // lea r10, [rbx + RTC_S_HS_IV]
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call rtc_dtls_wrap_record
    add x28, x28, #16
    add w23, w23, w8

    str w23, [x19, #1512]    // mov [rbx + RTC_FLIGHT_LEN], r14d

// Send Flight 2 UDP datagram
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov w2, w23
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto

    mov w14, #2    // mov dword [rbx + RTC_DTLS_STAGE], 2
    str w14, [x19, #36]
    call sys_now_us
    str x8, [x19, #88]    // mov [rbx + RTC_LAST_TX_US], rax
    mov w8, #0
    b rtc_dtls_handle_flight1.done

rtc_dtls_handle_flight1.fail:
    mov w8, #-1
rtc_dtls_handle_flight1.done:
    add x28, x28, #424
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// Internal: rtc_dtls_handle_flight2(rdi=peer, rsi=dg, edx=dg_len) -> eax = 0 ok, -1 fatal/mismatch
// Client parses ServerHello + encrypted ServerCert (strict SHA-256 FP check!) + ServerFin,
// derives app keys, and sends Flight 3 (encrypted ClientCert + ClientFin).
rtc_dtls_handle_flight2:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #456    // [0..319] pt_buf, [320..351] th, [352..383] fin_key, [384..415] exp_vd, [416] dg_off
// 6 pushes = 48 + 8 = 56; + 456 = 512 (16B aligned!)

    mov x19, x0
    mov x21, x1    // dg
    mov w22, w2    // dg_len
    mov w23, #0    // offset in dg

// --- Record 1: ServerHello (epoch=0, ct=22) ---
    cmp w22, #13
    b.lo rtc_dtls_handle_flight2.ignore
    ldrb w14, [x21]    // cmp byte [r12 + 0], DTLS_CT_HANDSHAKE
    cmp w14, #22
    b.ne rtc_dtls_handle_flight2.ignore
    // epoch 0
    ldrh w14, [x21, #3]
    cbnz w14, rtc_dtls_handle_flight2.ignore
    ldrh w24, [x21, #11]
    rev16 w14, w24
    bfi x24, x14, #0, #16
    add w8, w24, #13
    cmp w8, w22
    b.hi rtc_dtls_handle_flight2.ignore
    mov w23, w8    // next record offset

    add x20, x21, #13    // ServerHello hs msg
    cmp w24, #98
    b.lo rtc_dtls_handle_flight2.ignore
    ldrb w14, [x20]    // cmp byte [rbp + 0], DTLS_HT_SERVER_HELLO
    cmp w14, #2
    b.ne rtc_dtls_handle_flight2.ignore
    ldrh w14, [x20, #62]    // x25519
    mov w13, #7424
    cmp w14, w13
    b.ne rtc_dtls_handle_flight2.ignore
    ldrh w14, [x20, #64]    // 32B
    cmp w14, #8192
    b.ne rtc_dtls_handle_flight2.ignore

// Extract server_pub[32] & compute X25519 shared secret
    add x0, x19, #448    // lea rdi, [rbx + RTC_PEER_PUB]
    add x1, x20, #66
    mov w2, #32
    call mem_copy

    add x0, x19, #480    // lea rdi, [rbx + RTC_SHARED_SECRET]
    add x1, x19, #384    // lea rsi, [rbx + RTC_LOCAL_PRIV]
    add x2, x19, #448    // lea rdx, [rbx + RTC_PEER_PUB]
    call x25519_scalarmult

    add x0, x19, #480    // lea rdi, [rbx + RTC_SHARED_SECRET]
    adrp x1, rtc_zero32
    add x1, x1, :lo12:rtc_zero32
    mov w2, #32
    call rtc_ct_memeq
    cbnz w8, rtc_dtls_handle_flight2.fatal

// Hash ServerHello, snapshot TH2, derive HS keys
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x20
    mov w2, w24
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x28, #320
    call rtc_sha256_snapshot

    mov x0, x19
    add x1, x28, #320
    call rtc_dtls_derive_hs_keys

// --- Record 2: Encrypted Server Certificate (epoch=1, ct=22) ---
    add w8, w23, #13
    cmp w8, w22
    b.hi rtc_dtls_handle_flight2.fatal
    add x0, x21, x23
    ldrh w3, [x0, #11]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    add w1, w3, #13
    add w8, w23, w1
    cmp w8, w22
    b.hi rtc_dtls_handle_flight2.fatal
    add w23, w23, w1    // advance to Record 3
    add x2, x19, #1248    // lea rdx, [rbx + RTC_S_HS_KEY]
    add x3, x19, #1264    // lea rcx, [rbx + RTC_S_HS_IV]
    mov x4, x28    // pt_buf
    call rtc_dtls_unwrap_record
    cmp x8, #0
    b.mi rtc_dtls_handle_flight2.fatal
    mov w24, w8    // cert_msg_len

// STRICT SHA-256 FINGERPRINT VERIFICATION (FAIL CLOSED!)
    mov x0, x19
    mov x1, x28
    mov w2, w24
    call rtc_dtls_verify_peer_cert
    cmp w8, #0
    b.mi rtc_dtls_handle_flight2.fatal_ret    // alert already sent, state=CLOSED!

// Hash Server Certificate, snapshot TH3
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, w24
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x28, #320    // TH3
    call rtc_sha256_snapshot

// --- Record 3: Encrypted Server Finished (epoch=1, ct=22) ---
    add w8, w23, #13
    cmp w8, w22
    b.hi rtc_dtls_handle_flight2.fatal
    add x0, x21, x23
    ldrh w3, [x0, #11]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    add w1, w3, #13
    add w8, w23, w1
    cmp w8, w22
    b.hi rtc_dtls_handle_flight2.fatal
    add x2, x19, #1248    // lea rdx, [rbx + RTC_S_HS_KEY]
    add x3, x19, #1264    // lea rcx, [rbx + RTC_S_HS_IV]
    mov x4, x28
    call rtc_dtls_unwrap_record
    cmp x8, #44
    b.ne rtc_dtls_handle_flight2.fatal
    ldrb w14, [x28]    // cmp byte [rsp + 0], DTLS_HT_FINISHED
    cmp w14, #20
    b.ne rtc_dtls_handle_flight2.fatal

// Verify Server Finished HMAC-SHA256
    add x0, x19, #1088    // lea rdi, [rbx + RTC_S_HS_SECRET]
    adrp x1, rtc_lbl_finished
    add x1, x1, :lo12:rtc_lbl_finished
    mov w2, #8
    mov w3, #0
    mov w4, #0
    add x5, x28, #352    // s_fin_key
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x28, #352
    mov w1, #32
    add x2, x28, #320    // TH3
    mov w3, #32
    add x4, x28, #384    // expected verify_data
    call hmac_sha256

    add x0, x28, #12
    add x1, x28, #384
    mov w2, #32
    call rtc_ct_memeq
    cbz w8, rtc_dtls_handle_flight2.fatal

// Hash Server Finished, snapshot TH4 -> derive Application Traffic Keys!
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, #44
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x19, #1480    // lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_sha256_snapshot

    mov x0, x19
    add x1, x19, #1480    // lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_dtls_derive_app_keys

// --- Build & Send Flight 3: Encrypted Client Certificate + Client Finished ---
    mov w23, #0
    mov x0, x19
    mov x1, x28
    mov w2, #1    // msg_seq = 1
    call rtc_dtls_build_cert_msg
    mov w24, w8

// Hash Client Certificate, snapshot TH5
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, w24
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x28, #320    // TH5
    call rtc_sha256_snapshot

    add x0, x19, #1664    // lea rdi, [rbx + RTC_FLIGHT_BUF]
    mov w14, #22    // mov sil, DTLS_CT_HANDSHAKE
    bfi x1, x14, #0, #8
    mov w2, #1
    ldr x3, [x19, #1352]    // mov rcx, [rbx + RTC_TX_SEQ_E1]
    ldr x14, [x19, #1352]    // inc qword [rbx + RTC_TX_SEQ_E1]
    add x14, x14, #1
    str x14, [x19, #1352]
    mov x4, x28
    mov w5, w24
    add x8, x19, #1216    // lea rax, [rbx + RTC_C_HS_KEY]
    add x9, x19, #1232    // lea r10, [rbx + RTC_C_HS_IV]
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call rtc_dtls_wrap_record
    add x28, x28, #16
    add w23, w23, w8

// Client Finished
    add x0, x19, #1056    // lea rdi, [rbx + RTC_C_HS_SECRET]
    adrp x1, rtc_lbl_finished
    add x1, x1, :lo12:rtc_lbl_finished
    mov w2, #8
    mov w3, #0
    mov w4, #0
    add x5, x28, #352    // c_fin_key
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x28, #352
    mov w1, #32
    add x2, x28, #320    // TH5
    mov w3, #32
    add x4, x28, #12
    call hmac_sha256

    mov x0, x28
    mov w14, #20    // mov sil, DTLS_HT_FINISHED
    bfi x1, x14, #0, #8
    mov w2, #32
    mov w3, #2    // msg_seq = 2
    call rtc_write_hs_hdr

    add x0, x19, x23    // lea rdi, [rbx + RTC_FLIGHT_BUF + r14]
    add x0, x0, #1664
    mov w14, #22    // mov sil, DTLS_CT_HANDSHAKE
    bfi x1, x14, #0, #8
    mov w2, #1
    ldr x3, [x19, #1352]    // mov rcx, [rbx + RTC_TX_SEQ_E1]
    ldr x14, [x19, #1352]    // inc qword [rbx + RTC_TX_SEQ_E1]
    add x14, x14, #1
    str x14, [x19, #1352]
    mov x4, x28
    mov w5, #44
    add x8, x19, #1216    // lea rax, [rbx + RTC_C_HS_KEY]
    add x9, x19, #1232    // lea r10, [rbx + RTC_C_HS_IV]
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call rtc_dtls_wrap_record
    add x28, x28, #16
    add w23, w23, w8

    str w23, [x19, #1512]    // mov [rbx + RTC_FLIGHT_LEN], r14d

// Send Flight 3 UDP datagram
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov w2, w23
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto

    mov w14, #3    // mov dword [rbx + RTC_DTLS_STAGE], 3  ; DTLS established!
    str w14, [x19, #36]
    str xzr, [x19, #88]    // mov qword [rbx + RTC_LAST_TX_US], 0  ; trigger immediate SCTP INIT!
    mov w8, #0
    b rtc_dtls_handle_flight2.done

rtc_dtls_handle_flight2.ignore:
    mov w8, #0
    b rtc_dtls_handle_flight2.done

rtc_dtls_handle_flight2.fatal:
    mov x0, x19
    mov w14, #2    // fatal
    bfi x1, x14, #0, #8
    mov w14, #51    // decrypt_error
    bfi x2, x14, #0, #8
    call rtc_dtls_send_alert
    mov w14, #3    // mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    str w14, [x19, #4]
    mov w14, #-1    // mov dword [rbx + RTC_ERR_CODE], -1
    str w14, [x19, #84]
rtc_dtls_handle_flight2.fatal_ret:
    mov w8, #-1
rtc_dtls_handle_flight2.done:
    add x28, x28, #456
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// Internal: rtc_dtls_handle_flight3(rdi=peer, rsi=dg, edx=dg_len) -> eax = 0 ok, -1 fatal/mismatch
// Server verifies Client Certificate SHA-256 fingerprint + Client Finished, derives app keys.
rtc_dtls_handle_flight3:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #432    // [0..319] pt_buf, [320..351] TH5, [352..383] c_fin_key, [384..415] exp_vd
// 5 pushes = 40 + 8 = 48; + 432 = 480 (16B aligned!)

    mov x19, x0
    mov x21, x1
    mov w22, w2
    mov w23, #0

// --- Record 1: Encrypted Client Certificate (epoch=1) ---
    cmp w22, #13
    b.lo rtc_dtls_handle_flight3.ignore
    ldrh w14, [x21, #3]    // epoch 1 BE
    cmp w14, #256
    b.ne rtc_dtls_handle_flight3.ignore
    ldrh w3, [x21, #11]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    add w1, w3, #13
    cmp w1, w22
    b.hi rtc_dtls_handle_flight3.ignore
    mov w23, w1

    mov x0, x21
    add x2, x19, #1216    // lea rdx, [rbx + RTC_C_HS_KEY]
    add x3, x19, #1232    // lea rcx, [rbx + RTC_C_HS_IV]
    mov x4, x28
    call rtc_dtls_unwrap_record
    cmp x8, #0
    b.mi rtc_dtls_handle_flight3.fatal
    mov w24, w8

// STRICT SHA-256 FINGERPRINT VERIFICATION (MUTUAL FAIL-CLOSED!)
    mov x0, x19
    mov x1, x28
    mov w2, w24
    call rtc_dtls_verify_peer_cert
    cmp w8, #0
    b.mi rtc_dtls_handle_flight3.fatal_ret

// Hash Client Certificate, snapshot TH5
    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    mov x1, x28
    mov w2, w24
    call sha256_update

    add x0, x19, #1368    // lea rdi, [rbx + RTC_TRANSCRIPT]
    add x1, x28, #320    // TH5
    call rtc_sha256_snapshot

// --- Record 2: Encrypted Client Finished (epoch=1) ---
    add w8, w23, #13
    cmp w8, w22
    b.hi rtc_dtls_handle_flight3.fatal
    add x0, x21, x23
    ldrh w3, [x0, #11]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    add w1, w3, #13
    add w8, w23, w1
    cmp w8, w22
    b.hi rtc_dtls_handle_flight3.fatal
    add x2, x19, #1216    // lea rdx, [rbx + RTC_C_HS_KEY]
    add x3, x19, #1232    // lea rcx, [rbx + RTC_C_HS_IV]
    mov x4, x28
    call rtc_dtls_unwrap_record
    cmp x8, #44
    b.ne rtc_dtls_handle_flight3.fatal
    ldrb w14, [x28]    // cmp byte [rsp + 0], DTLS_HT_FINISHED
    cmp w14, #20
    b.ne rtc_dtls_handle_flight3.fatal

// Verify Client Finished HMAC-SHA256
    add x0, x19, #1056    // lea rdi, [rbx + RTC_C_HS_SECRET]
    adrp x1, rtc_lbl_finished
    add x1, x1, :lo12:rtc_lbl_finished
    mov w2, #8
    mov w3, #0
    mov w4, #0
    add x5, x28, #352
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

    add x0, x28, #352
    mov w1, #32
    add x2, x28, #320    // TH5
    mov w3, #32
    add x4, x28, #384
    call hmac_sha256

    add x0, x28, #12
    add x1, x28, #384
    mov w2, #32
    call rtc_ct_memeq
    cbz w8, rtc_dtls_handle_flight3.fatal

// Derive Application Traffic Keys from saved RTC_TH_AFTER_SFIN!
    mov x0, x19
    add x1, x19, #1480    // lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_dtls_derive_app_keys

    mov w14, #3    // mov dword [rbx + RTC_DTLS_STAGE], 3  ; DTLS established!
    str w14, [x19, #36]
    mov w8, #0
    b rtc_dtls_handle_flight3.done

rtc_dtls_handle_flight3.ignore:
    mov w8, #0
    b rtc_dtls_handle_flight3.done

rtc_dtls_handle_flight3.fatal:
    mov x0, x19
    mov w14, #2
    bfi x1, x14, #0, #8
    mov w14, #51
    bfi x2, x14, #0, #8
    call rtc_dtls_send_alert
    mov w14, #3    // mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    str w14, [x19, #4]
    mov w14, #-1    // mov dword [rbx + RTC_ERR_CODE], -1
    str w14, [x19, #84]
rtc_dtls_handle_flight3.fatal_ret:
    mov w8, #-1
rtc_dtls_handle_flight3.done:
    add x28, x28, #432
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 5: SCTP over DTLS (RFC 4960) + DCEP (RFC 8832)
// ============================================================================

// Internal: rtc_send_sctp_pkt(rdi=peer, rsi=chunk_buf, edx=chunk_len, ecx=vtag) -> eax = 0 ok, -1 err
// Wraps chunk in 12-byte SCTP common header + CRC32c, encrypts in DTLS epoch=2 AppData, sends UDP.
rtc_send_sctp_pkt:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    sub x28, x28, #2320    // [0..2319] sctp_pkt buffer; 5 pushes=40+8=48, +2320=2368 (16B aligned)

    mov x19, x0
    mov x21, x1    // chunk_buf
    mov w22, w2    // chunk_len
    mov w23, w3    // vtag

    cmp w22, #2280
    b.hi rtc_send_sctp_pkt.fail

// 12-byte SCTP Common Header
    ldr w8, [x19, #72]    // mov eax, [rbx + RTC_LOCAL_SCTP_PORT]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28]
    ldr w8, [x19, #76]    // mov eax, [rbx + RTC_REMOTE_SCTP_PORT]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28, #2]
    mov w8, w23
    rev w8, w8
    str w8, [x28, #4]
    str wzr, [x28, #8]    // CRC32c placeholder = 0

// Copy chunk + zero pad to 4-byte multiple
    add x0, x28, #12
    mov x1, x21
    mov w2, w22
    call mem_copy

    add w20, w22, #12
rtc_send_sctp_pkt.pad4:
    tst w20, #0x3
    b.eq rtc_send_sctp_pkt.pad4_done
    strb wzr, [x28, x20]
    add w20, w20, #1
    b rtc_send_sctp_pkt.pad4
rtc_send_sctp_pkt.pad4_done:

// Compute CRC32c (little-endian per RFC 4960 Section 6.8 / RFC 3309)
    mov x0, x28
    mov w1, w20
    call rtc_crc32c
    str w8, [x28, #8]

// Select TX app key/iv (client uses c_ap, server uses s_ap)
    ldr w14, [x19, #16]    // cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    cmp w14, #1
    b.eq rtc_send_sctp_pkt.use_cap
    add x8, x19, #1312    // lea rax, [rbx + RTC_S_AP_KEY]
    add x9, x19, #1328    // lea r10, [rbx + RTC_S_AP_IV]
    b rtc_send_sctp_pkt.wrap
rtc_send_sctp_pkt.use_cap:
    add x8, x19, #1280    // lea rax, [rbx + RTC_C_AP_KEY]
    add x9, x19, #1296    // lea r10, [rbx + RTC_C_AP_IV]
rtc_send_sctp_pkt.wrap:
    add x0, x19, #8192    // lea rdi, [rbx + RTC_TX_BUF]
    add x0, x0, #3232
    mov w14, #23    // mov sil, DTLS_CT_APPDATA
    bfi x1, x14, #0, #8
    mov w2, #2    // epoch 2
    ldr x3, [x19, #1360]    // mov rcx, [rbx + RTC_TX_SEQ_E2]
    ldr x14, [x19, #1360]    // inc qword [rbx + RTC_TX_SEQ_E2]
    add x14, x14, #1
    str x14, [x19, #1360]
    mov x4, x28
    mov w5, w20
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call rtc_dtls_wrap_record
    add x28, x28, #16

    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #8192    // lea rsi, [rbx + RTC_TX_BUF]
    add x1, x1, #3232
    mov w2, w8
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    cmp x8, #0
    b.mi rtc_send_sctp_pkt.fail
    mov w8, #0
    b rtc_send_sctp_pkt.done
rtc_send_sctp_pkt.fail:
    mov w8, #-1
rtc_send_sctp_pkt.done:
    add x28, x28, #2320
    ldp x23, x22, [x28], #16
    ldp x21, x20, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_sctp_send_init(rdi=peer)
rtc_sctp_send_init:
    str x19, [x28, #-8]!
    sub x28, x28, #32    // 20B INIT chunk; 8+8+32=48 (16B aligned)
    mov x19, x0
    mov w14, #1    // mov byte [rsp + 0], SCTP_CHUNK_INIT
    strb w14, [x28]
    strb wzr, [x28, #1]
    mov w14, #5120    // be16(20)
    strh w14, [x28, #2]
    ldr w8, [x19, #1600]    // mov eax, [rbx + RTC_LOCAL_VTAG]
    rev w8, w8
    str w8, [x28, #4]
    mov w14, #256    // be32(65536) a_rwnd
    str w14, [x28, #8]
    mov w14, #4096    // be16(16) out streams
    strh w14, [x28, #12]
    mov w14, #4096    // be16(16) in streams
    strh w14, [x28, #14]
    ldr w8, [x19, #1608]    // mov eax, [rbx + RTC_TX_TSN]
    rev w8, w8
    str w8, [x28, #16]
    mov x0, x19
    mov x1, x28
    mov w2, #20
    mov w3, #0    // INIT uses vtag=0
    call rtc_send_sctp_pkt
    add x28, x28, #32
    ldr x19, [x28], #8
    return

// Internal: rtc_sctp_send_init_ack(rdi=peer)
rtc_sctp_send_init_ack:
    str x19, [x28, #-8]!
    sub x28, x28, #32    // 28B INIT_ACK chunk; 8+8+32=48 (16B aligned)
    mov x19, x0
    mov w14, #2    // mov byte [rsp + 0], SCTP_CHUNK_INIT_ACK
    strb w14, [x28]
    strb wzr, [x28, #1]
    mov w14, #7168    // be16(28)
    strh w14, [x28, #2]
    ldr w8, [x19, #1600]    // mov eax, [rbx + RTC_LOCAL_VTAG]
    rev w8, w8
    str w8, [x28, #4]
    mov w14, #256    // be32(65536)
    str w14, [x28, #8]
    mov w14, #4096
    strh w14, [x28, #12]
    mov w14, #4096
    strh w14, [x28, #14]
    ldr w8, [x19, #1608]    // mov eax, [rbx + RTC_TX_TSN]
    rev w8, w8
    str w8, [x28, #16]
// State Cookie Parameter (type=0x0007, len=8, value=peer_vtag)
    mov w14, #1792
    strh w14, [x28, #20]
    mov w14, #2048
    strh w14, [x28, #22]
    ldr w8, [x19, #1604]    // mov eax, [rbx + RTC_PEER_VTAG]
    rev w8, w8
    str w8, [x28, #24]
    mov x0, x19
    mov x1, x28
    mov w2, #28
    ldr w3, [x19, #1604]    // mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add x28, x28, #32
    ldr x19, [x28], #8
    return

// Internal: rtc_sctp_send_cookie_echo(rdi=peer)
rtc_sctp_send_cookie_echo:
    str x19, [x28, #-8]!
    sub x28, x28, #48    // 4 + cookie_len (up to 32B); 8+8+48=64
    mov x19, x0
    ldr w3, [x19, #1620]    // mov ecx, [rbx + RTC_COOKIE_LEN]
    cmp w3, #32
    b.ls rtc_sctp_send_cookie_echo.ck_ok
    mov w3, #32
rtc_sctp_send_cookie_echo.ck_ok:
    mov w14, #10    // mov byte [rsp + 0], SCTP_CHUNK_COOKIE_ECHO
    strb w14, [x28]
    strb wzr, [x28, #1]
    add w8, w3, #4
    mov w2, w8
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28, #2]
    str x2, [x28, #-8]!
    add x0, x28, #12
    add x1, x19, #1624    // lea rsi, [rbx + RTC_COOKIE]
    mov w2, w3
    call mem_copy
    ldr x2, [x28], #8
    mov x0, x19
    mov x1, x28
// edx = 4 + cookie_len
    ldr w3, [x19, #1604]    // mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add x28, x28, #48
    ldr x19, [x28], #8
    return

// Internal: rtc_sctp_send_cookie_ack(rdi=peer)
rtc_sctp_send_cookie_ack:
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0
    mov w14, #11    // mov byte [rsp + 0], SCTP_CHUNK_COOKIE_ACK
    strb w14, [x28]
    strb wzr, [x28, #1]
    mov w14, #1024    // be16(4)
    strh w14, [x28, #2]
    mov x0, x19
    mov x1, x28
    mov w2, #4
    ldr w3, [x19, #1604]    // mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add x28, x28, #16
    ldr x19, [x28], #8
    return

// Internal: rtc_sctp_send_sack(rdi=peer, esi=cum_tsn)
rtc_sctp_send_sack:
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0
    mov w14, #3    // mov byte [rsp + 0], SCTP_CHUNK_SACK
    strb w14, [x28]
    strb wzr, [x28, #1]
    mov w14, #4096    // be16(16)
    strh w14, [x28, #2]
    mov w8, w1
    rev w8, w8
    str w8, [x28, #4]    // cumulative_tsn_ack
    mov w14, #256    // be32(65536) a_rwnd
    str w14, [x28, #8]
    strh wzr, [x28, #12]    // num_gap_ack_blocks = 0
    strh wzr, [x28, #14]    // num_dup_tsns = 0
    mov x0, x19
    mov x1, x28
    mov w2, #16
    ldr w3, [x19, #1604]    // mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add x28, x28, #16
    ldr x19, [x28], #8
    return

// Internal: rtc_sctp_send_data(rdi=peer, rsi=payload, edx=payload_len, ecx=ppid) -> eax = 0 ok, -1 err
rtc_sctp_send_data:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #2248    // [0..2239] DATA chunk; 4 pushes=32+8=40, +2248=2288 (16B aligned)

    mov x19, x0
    mov x21, x1
    mov w22, w2
    mov w23, w3

    cmp w22, #2200
    b.hi rtc_sctp_send_data.fail

    strb wzr, [x28]    // mov byte [rsp + 0], SCTP_CHUNK_DATA
    mov w14, #3    // B|E = single ordered reliable message
    strb w14, [x28, #1]
    add w8, w22, #16
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28, #2]
// TSN
    ldr w8, [x19, #1608]    // mov eax, [rbx + RTC_TX_TSN]
    ldr w14, [x19, #1608]    // inc dword [rbx + RTC_TX_TSN]
    add w14, w14, #1
    str w14, [x19, #1608]
    rev w8, w8
    str w8, [x28, #4]
// Stream ID = 0
    strh wzr, [x28, #8]
// Stream Sequence Number
    ldrh w8, [x19, #1616]    // movzx eax, word [rbx + RTC_TX_SSN]
    ldrh w14, [x19, #1616]    // inc word [rbx + RTC_TX_SSN]
    add w14, w14, #1
    strh w14, [x19, #1616]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28, #10]
// PPID
    mov w8, w23
    rev w8, w8
    str w8, [x28, #12]

// Copy payload
    add x0, x28, #16
    mov x1, x21
    mov w2, w22
    call mem_copy

    mov x0, x19
    mov x1, x28
    add w2, w22, #16
    ldr w3, [x19, #1604]    // mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    b rtc_sctp_send_data.done
rtc_sctp_send_data.fail:
    mov w8, #-1
rtc_sctp_send_data.done:
    add x28, x28, #2248
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_dcep_send_open(rdi=peer)
rtc_dcep_send_open:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #88    // 12 + 64B label; 8+16+88=112 (16B aligned)
    mov x19, x0
    ldr w21, [x19, #368]    // mov r12d, [rbx + RTC_CHAN_LABEL_LEN]
    cmp w21, #64
    b.ls rtc_dcep_send_open.lb_ok
    mov w21, #64
rtc_dcep_send_open.lb_ok:
    mov w14, #3    // mov byte [rsp + 0], DCEP_OPEN  ; 0x03 DATA_CHANNEL_OPEN
    strb w14, [x28]
    strb wzr, [x28, #1]    // DATA_CHANNEL_RELIABLE
    strh wzr, [x28, #2]    // priority
    str wzr, [x28, #4]    // reliability param
    mov w8, w21
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28, #8]    // label_len BE
    strh wzr, [x28, #10]    // protocol_len = 0
    add x0, x28, #12
    add x1, x19, #304    // lea rsi, [rbx + RTC_CHAN_LABEL]
    mov w2, w21
    call mem_copy

    mov x0, x19
    mov x1, x28
    add w2, w21, #12
    mov w3, #50    // mov ecx, SCTP_PPID_DCEP
    call rtc_sctp_send_data
    add x28, x28, #88
    ldp x21, x19, [x28], #16
    return

// Internal: rtc_dcep_send_ack(rdi=peer)
rtc_dcep_send_ack:
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0
    mov w14, #2    // mov byte [rsp + 0], DCEP_ACK  ; 0x02 DATA_CHANNEL_ACK
    strb w14, [x28]
    mov x0, x19
    mov x1, x28
    mov w2, #1
    mov w3, #50    // mov ecx, SCTP_PPID_DCEP
    call rtc_sctp_send_data
    add x28, x28, #16
    ldr x19, [x28], #8
    return

// Internal: rtc_handle_sctp(rdi=peer, rsi=pkt, edx=pkt_len)
rtc_handle_sctp:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x19, x0
    mov x21, x1
    mov w22, w2

    cmp w22, #16
    b.lo rtc_handle_sctp.done

// Verify CRC32c checksum (little-endian at offset 8)
    ldr w23, [x21, #8]    // saved checksum
    str wzr, [x21, #8]
    mov x0, x21
    mov w1, w22
    call rtc_crc32c
    str w23, [x21, #8]    // restore
    cmp w8, w23
    b.ne rtc_handle_sctp.done    // bad CRC32c -> drop!

// Extract vtag (BE) & chunk header at offset 12
    ldr w23, [x21, #4]
    rev w23, w23    // pkt_vtag
    ldrb w8, [x21, #12]    // chunk_type
    ldrh w24, [x21, #14]
    rev16 w14, w24    // chunk_len
    bfi x24, x14, #0, #16
    add w3, w24, #12
    cmp w3, w22
    b.hi rtc_handle_sctp.done

    and w14, w8, #0xff    // cmp al, SCTP_CHUNK_INIT
    cmp w14, #1
    b.eq rtc_handle_sctp.on_init
// All non-INIT chunks must match local_vtag
    ldr w15, [x19, #1600]    // cmp r14d, [rbx + RTC_LOCAL_VTAG]
    cmp w23, w15
    b.ne rtc_handle_sctp.done

    and w14, w8, #0xff    // cmp al, SCTP_CHUNK_INIT_ACK
    cmp w14, #2
    b.eq rtc_handle_sctp.on_init_ack
    and w14, w8, #0xff    // cmp al, SCTP_CHUNK_COOKIE_ECHO
    cmp w14, #10
    b.eq rtc_handle_sctp.on_cookie_echo
    and w14, w8, #0xff    // cmp al, SCTP_CHUNK_COOKIE_ACK
    cmp w14, #11
    b.eq rtc_handle_sctp.on_cookie_ack
    // cmp al, SCTP_CHUNK_DATA
    and w14, w8, #0xff
    cbz w14, rtc_handle_sctp.on_data
    b rtc_handle_sctp.done    // SACK or other -> ok

rtc_handle_sctp.on_init:
    cmp w24, #20
    b.lo rtc_handle_sctp.done
    ldr w8, [x21, #16]    // initiate_tag
    rev w8, w8
    cbz w8, rtc_handle_sctp.done
    str w8, [x19, #1604]    // mov [rbx + RTC_PEER_VTAG], eax
    ldr w8, [x21, #28]    // initial_tsn
    rev w8, w8
    str w8, [x19, #1612]    // mov [rbx + RTC_RX_TSN], eax
    ldr w14, [x19, #40]    // cmp dword [rbx + RTC_SCTP_STAGE], 2
    cmp w14, #2
    b.hs rtc_handle_sctp.send_ia
    mov w14, #2    // mov dword [rbx + RTC_SCTP_STAGE], 2
    str w14, [x19, #40]
rtc_handle_sctp.send_ia:
    mov x0, x19
    call rtc_sctp_send_init_ack
    b rtc_handle_sctp.done

rtc_handle_sctp.on_init_ack:
    cmp w24, #28
    b.lo rtc_handle_sctp.done
    ldr w8, [x21, #16]
    rev w8, w8
    cbz w8, rtc_handle_sctp.done
    str w8, [x19, #1604]    // mov [rbx + RTC_PEER_VTAG], eax
    ldr w8, [x21, #28]
    rev w8, w8
    str w8, [x19, #1612]    // mov [rbx + RTC_RX_TSN], eax
// Extract State Cookie param (type 0x0007 at offset 32)
    ldrh w3, [x21, #34]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    cmp w3, #4
    b.lo rtc_handle_sctp.done
    sub w3, w3, #4
    cmp w3, #32
    b.ls rtc_handle_sctp.ck_sz
    mov w3, #32
rtc_handle_sctp.ck_sz:
    str w3, [x19, #1620]    // mov [rbx + RTC_COOKIE_LEN], ecx
    add x0, x19, #1624    // lea rdi, [rbx + RTC_COOKIE]
    add x1, x21, #36
    mov w2, w3
    call mem_copy
    mov w14, #2    // mov dword [rbx + RTC_SCTP_STAGE], 2
    str w14, [x19, #40]
    mov x0, x19
    call rtc_sctp_send_cookie_echo
    call sys_now_us
    str x8, [x19, #88]    // mov [rbx + RTC_LAST_TX_US], rax
    b rtc_handle_sctp.done

rtc_handle_sctp.on_cookie_echo:
    mov w14, #3    // mov dword [rbx + RTC_SCTP_STAGE], 3
    str w14, [x19, #40]
    mov x0, x19
    call rtc_sctp_send_cookie_ack
    b rtc_handle_sctp.done

rtc_handle_sctp.on_cookie_ack:
    mov w14, #3    // mov dword [rbx + RTC_SCTP_STAGE], 3
    str w14, [x19, #40]
    // cmp dword [rbx + RTC_DCEP_STAGE], 0
    ldr w14, [x19, #44]
    cbnz w14, rtc_handle_sctp.done
    mov w14, #1    // mov dword [rbx + RTC_DCEP_STAGE], 1
    str w14, [x19, #44]
    mov x0, x19
    call rtc_dcep_send_open
    call sys_now_us
    str x8, [x19, #88]    // mov [rbx + RTC_LAST_TX_US], rax
    b rtc_handle_sctp.done

rtc_handle_sctp.on_data:
    cmp w24, #16
    b.lo rtc_handle_sctp.done
// Extract TSN (at +16), PPID (at +24), user_data (at +28, len = chunk_len - 16)
    ldr w8, [x21, #16]
    rev w8, w8
    str w8, [x19, #1612]    // mov [rbx + RTC_RX_TSN], eax
// Always send SACK
    mov x0, x19
    mov w1, w8
    call rtc_sctp_send_sack

    ldr w8, [x21, #24]
    rev w8, w8    // PPID
    sub w2, w24, #16    // user_data_len
    add x1, x21, #28    // user_data_ptr

    cmp w8, #50    // cmp eax, SCTP_PPID_DCEP
    b.eq rtc_handle_sctp.on_dcep
    cmp w8, #51    // cmp eax, SCTP_PPID_STRING
    b.eq rtc_handle_sctp.on_app_msg
    cmp w8, #53    // cmp eax, SCTP_PPID_BINARY
    b.eq rtc_handle_sctp.on_app_msg
    b rtc_handle_sctp.done

rtc_handle_sctp.on_dcep:
    cbz w2, rtc_handle_sctp.done
    ldrb w3, [x1]
    and w14, w3, #0xff    // cmp cl, DCEP_OPEN
    cmp w14, #3
    b.eq rtc_handle_sctp.on_dcep_open
    and w14, w3, #0xff    // cmp cl, DCEP_ACK
    cmp w14, #2
    b.eq rtc_handle_sctp.on_dcep_ack
    b rtc_handle_sctp.done

rtc_handle_sctp.on_dcep_open:
// Parse label if present (bytes 8..9 BE label_len, bytes 12.. label)
    cmp w2, #12
    b.lo rtc_handle_sctp.send_dcep_ack
    ldrh w8, [x1, #8]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    add w3, w8, #12
    cmp w3, w2
    b.hi rtc_handle_sctp.send_dcep_ack
    cmp w8, #64
    b.ls rtc_handle_sctp.dl_ok
    mov w8, #64
rtc_handle_sctp.dl_ok:
    cbz w8, rtc_handle_sctp.send_dcep_ack
    str w8, [x19, #368]    // mov [rbx + RTC_CHAN_LABEL_LEN], eax
    str x1, [x28, #-8]!
    add x0, x19, #304    // lea rdi, [rbx + RTC_CHAN_LABEL]
    add x1, x1, #12
    mov w2, w8
    call mem_copy
    ldr x1, [x28], #8
    // cmp dword [rbx + RTC_CHAN_COUNT], 0
    ldr w14, [x19, #52]
    cbnz w14, rtc_handle_sctp.send_dcep_ack
    mov w14, #1    // mov dword [rbx + RTC_CHAN_COUNT], 1
    str w14, [x19, #52]
rtc_handle_sctp.send_dcep_ack:
    mov w14, #3    // mov dword [rbx + RTC_SCTP_STAGE], 3
    str w14, [x19, #40]
    mov w14, #2    // mov dword [rbx + RTC_DCEP_STAGE], 2
    str w14, [x19, #44]
    mov w14, #2    // mov dword [rbx + RTC_STATE], RTC_ST_OPEN
    str w14, [x19, #4]
    mov x0, x19
    call rtc_dcep_send_ack
    b rtc_handle_sctp.done

rtc_handle_sctp.on_dcep_ack:
    mov w14, #2    // mov dword [rbx + RTC_DCEP_STAGE], 2
    str w14, [x19, #44]
    mov w14, #2    // mov dword [rbx + RTC_STATE], RTC_ST_OPEN
    str w14, [x19, #4]
    b rtc_handle_sctp.done

rtc_handle_sctp.on_app_msg:
// Enqueue application message for webrtc_recv()
    mov x0, x19
// rsi = user_data_ptr, edx = user_data_len
    call rtc_rxq_push

rtc_handle_sctp.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 6: UDP Demultiplexer, Retransmit Driver & Public WebRTC API
// ============================================================================

// Internal: rtc_process_udp_rx(rdi=peer) -> eax = 0 ok, -1 fatal error
// Drains all available UDP packets (non-blocking) and dispatches STUN / DTLS / SCTP.
rtc_process_udp_rx:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #2400    // [0..15] src_sa, [16..19] sa_len, [32..2383] dtls_pt
// 3 pushes=24+8=32, +2400=2432 (16B aligned)
    mov x19, x0

rtc_process_udp_rx.rx_loop:
    mov w14, #16
    str w14, [x28, #16]
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #12288    // lea rsi, [rbx + RTC_RX_BUF]
    add x1, x1, #1568
    mov w2, #2400    // mov edx, RTC_IO_MAX
    mov w3, #64    // mov ecx, RTC_MSG_DONTWAIT
    mov x4, x28    // src_sa
    add x5, x28, #16    // &sa_len
    call sys_recvfrom
    cmp x8, #0
    b.le rtc_process_udp_rx.done_ok    // EAGAIN or empty

    mov w21, w8    // pkt_len
    add x22, x19, #12288    // lea r13, [rbx + RTC_RX_BUF]
    add x22, x22, #1568
    ldrb w8, [x22]

// RFC 7983 demultiplexing by first byte:
//   0..3     -> STUN
//   20..63   -> DTLS
//   128..191 -> SRTP / RTP
    and w14, w8, #0xff
    cmp w14, #3
    b.ls rtc_process_udp_rx.dispatch_stun
    and w14, w8, #0xff    // cmp al, DTLS_CT_ALERT
    cmp w14, #21
    b.eq rtc_process_udp_rx.dispatch_alert
    and w14, w8, #0xff    // cmp al, DTLS_CT_HANDSHAKE
    cmp w14, #22
    b.eq rtc_process_udp_rx.dispatch_hs
    and w14, w8, #0xff    // cmp al, DTLS_CT_APPDATA
    cmp w14, #23
    b.eq rtc_process_udp_rx.dispatch_app
    and w14, w8, #0xff
    cmp w14, #128
    b.lo rtc_process_udp_rx.rx_loop
    and w14, w8, #0xff
    cmp w14, #191
    b.ls rtc_process_udp_rx.dispatch_srtp
    b rtc_process_udp_rx.rx_loop

rtc_process_udp_rx.dispatch_srtp:
    mov x0, x19
    mov x1, x22
    mov w2, w21
    call rtc_handle_srtp
// Stop draining if a complete VP8 frame is ready or an SRTP auth error fired
    ldr w8, [x19, #112]    // mov eax, [rbx + RTC_PEER_ID]
    lsl x8, x8, #8    // shl rax, RTC_VID_SHIFT
    adrp x3, g_rtc_vid
    add x3, x3, :lo12:g_rtc_vid
    add x8, x8, x3
    // cmp dword [rax + VID_HAS_READY], 0
    ldr w14, [x8, #64]
    cbnz w14, rtc_process_udp_rx.done_ok
    // cmp dword [rax + VID_LAST_AUTH_ERR], 0
    ldr w14, [x8, #20]
    cbnz w14, rtc_process_udp_rx.done_ok
    b rtc_process_udp_rx.rx_loop

rtc_process_udp_rx.dispatch_stun:
    mov x0, x19
    mov x1, x22
    mov w2, w21
    mov x3, x28    // src_sa
    call rtc_handle_stun
    b rtc_process_udp_rx.rx_loop

rtc_process_udp_rx.dispatch_alert:
    cmp w21, #15
    b.lo rtc_process_udp_rx.rx_loop
    ldrb w14, [x22, #13]    // fatal alert level
    cmp w14, #2
    b.ne rtc_process_udp_rx.rx_loop
    mov w14, #3    // mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    str w14, [x19, #4]
    mov w14, #-1    // mov dword [rbx + RTC_ERR_CODE], -1
    str w14, [x19, #84]
    mov w8, #-1
    b rtc_process_udp_rx.ret

rtc_process_udp_rx.dispatch_hs:
    cmp w21, #13
    b.lo rtc_process_udp_rx.rx_loop
    ldr w14, [x19, #16]    // cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    cmp w14, #1
    b.eq rtc_process_udp_rx.hs_as_client

// Server handling DTLS handshake records:
    ldrh w8, [x22, #3]
    rev16 w14, w8    // epoch
    bfi x8, x14, #0, #16
    cbnz w8, rtc_process_udp_rx.srv_e1
// Epoch 0: ClientHello
    // cmp dword [rbx + RTC_DTLS_STAGE], 0
    ldr w14, [x19, #36]
    cbz w14, rtc_process_udp_rx.srv_f1
    ldr w14, [x19, #36]    // cmp dword [rbx + RTC_DTLS_STAGE], 2
    cmp w14, #2
    b.ne rtc_process_udp_rx.rx_loop
// Retransmit cached Flight 2
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    ldr w2, [x19, #1512]    // mov edx, [rbx + RTC_FLIGHT_LEN]
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    b rtc_process_udp_rx.rx_loop
rtc_process_udp_rx.srv_f1:
    ldrh w2, [x22, #11]
    rev16 w14, w2
    bfi x2, x14, #0, #16
    add w8, w2, #13
    cmp w8, w21
    b.hi rtc_process_udp_rx.rx_loop
    mov x0, x19
    add x1, x22, #13
    call rtc_dtls_handle_flight1
    b rtc_process_udp_rx.rx_loop

rtc_process_udp_rx.srv_e1:
    ldr w14, [x19, #36]    // cmp dword [rbx + RTC_DTLS_STAGE], 2
    cmp w14, #2
    b.ne rtc_process_udp_rx.rx_loop
    mov x0, x19
    mov x1, x22
    mov w2, w21
    call rtc_dtls_handle_flight3
    cmp w8, #0
    b.mi rtc_process_udp_rx.ret    // fingerprint mismatch -> fail closed!
    b rtc_process_udp_rx.rx_loop

rtc_process_udp_rx.hs_as_client:
    ldr w14, [x19, #36]    // cmp dword [rbx + RTC_DTLS_STAGE], 1
    cmp w14, #1
    b.eq rtc_process_udp_rx.cli_f2
    ldr w14, [x19, #36]    // cmp dword [rbx + RTC_DTLS_STAGE], 3
    cmp w14, #3
    b.ne rtc_process_udp_rx.rx_loop
// Peer retransmitted Flight 2 -> resend cached Flight 3
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    ldr w2, [x19, #1512]    // mov edx, [rbx + RTC_FLIGHT_LEN]
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    b rtc_process_udp_rx.rx_loop
rtc_process_udp_rx.cli_f2:
    mov x0, x19
    mov x1, x22
    mov w2, w21
    call rtc_dtls_handle_flight2
    cmp w8, #0
    b.mi rtc_process_udp_rx.ret    // fingerprint mismatch -> fail closed!
    b rtc_process_udp_rx.rx_loop

rtc_process_udp_rx.dispatch_app:
    ldr w14, [x19, #36]    // cmp dword [rbx + RTC_DTLS_STAGE], 3
    cmp w14, #3
    b.ne rtc_process_udp_rx.rx_loop
// Decrypt epoch=2 DTLS Application Data using peer's app key/iv
    ldr w14, [x19, #16]    // cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    cmp w14, #1
    b.eq rtc_process_udp_rx.dec_srv_app
    add x2, x19, #1280    // lea rdx, [rbx + RTC_C_AP_KEY]
    add x3, x19, #1296    // lea rcx, [rbx + RTC_C_AP_IV]
    b rtc_process_udp_rx.do_dec_app
rtc_process_udp_rx.dec_srv_app:
    add x2, x19, #1312    // lea rdx, [rbx + RTC_S_AP_KEY]
    add x3, x19, #1328    // lea rcx, [rbx + RTC_S_AP_IV]
rtc_process_udp_rx.do_dec_app:
    mov x0, x22
    mov w1, w21
    add x4, x28, #32
    call rtc_dtls_unwrap_record
    cmp x8, #0
    b.mi rtc_process_udp_rx.rx_loop    // AEAD auth failure -> drop!

    mov x0, x19
    add x1, x28, #32
    mov w2, w8
    call rtc_handle_sctp
    b rtc_process_udp_rx.rx_loop

rtc_process_udp_rx.done_ok:
    mov w8, #0
rtc_process_udp_rx.ret:
    add x28, x28, #2400
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_drive_tx(rdi=peer) - Drives initial sends & timed retransmissions
rtc_drive_tx:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0

    call sys_now_us
    mov x21, x8
    ldr x3, [x19, #88]    // mov rcx, [rbx + RTC_LAST_TX_US]
    cbz x3, rtc_drive_tx.do_tx
    sub x8, x8, x3
    mov x13, #25000    // cmp rax, RTC_RETX_US
    cmp x8, x13
    b.lo rtc_drive_tx.done

rtc_drive_tx.do_tx:
    str x21, [x19, #88]    // mov [rbx + RTC_LAST_TX_US], r12

// Stage 1: ICE STUN Binding Request until valid response received
    // cmp dword [rbx + RTC_ICE_GOT_RESP], 0
    ldr w14, [x19, #32]
    cbnz w14, rtc_drive_tx.chk_dtls
    mov x0, x19
    call rtc_send_stun_request
    b rtc_drive_tx.done

rtc_drive_tx.chk_dtls:
    ldr w14, [x19, #36]    // cmp dword [rbx + RTC_DTLS_STAGE], 3
    cmp w14, #3
    b.eq rtc_drive_tx.chk_sctp

    ldr w14, [x19, #16]    // cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    cmp w14, #1
    b.ne rtc_drive_tx.srv_dtls_retx

// Client DTLS
    // cmp dword [rbx + RTC_DTLS_STAGE], 0
    ldr w14, [x19, #36]
    cbnz w14, rtc_drive_tx.cli_f1_retx
    mov x0, x19
    call rtc_dtls_send_flight1
    b rtc_drive_tx.done
rtc_drive_tx.cli_f1_retx:
// Retransmit cached Flight 1
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    ldr w2, [x19, #1512]    // mov edx, [rbx + RTC_FLIGHT_LEN]
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    b rtc_drive_tx.done

rtc_drive_tx.srv_dtls_retx:
    ldr w14, [x19, #36]    // cmp dword [rbx + RTC_DTLS_STAGE], 2
    cmp w14, #2
    b.ne rtc_drive_tx.done
// Retransmit cached Flight 2
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    ldr w2, [x19, #1512]    // mov edx, [rbx + RTC_FLIGHT_LEN]
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    b rtc_drive_tx.done

rtc_drive_tx.chk_sctp:
// Client initiates SCTP 4-way handshake + DCEP OPEN
    ldr w14, [x19, #16]    // cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    cmp w14, #1
    b.ne rtc_drive_tx.done
    ldr w8, [x19, #40]    // mov eax, [rbx + RTC_SCTP_STAGE]
    cbz w8, rtc_drive_tx.send_init
    cmp w8, #1
    b.eq rtc_drive_tx.retx_f3_init
    cmp w8, #2
    b.eq rtc_drive_tx.retx_cookie
// SCTP established -> DCEP
    ldr w14, [x19, #44]    // cmp dword [rbx + RTC_DCEP_STAGE], 2
    cmp w14, #2
    b.hs rtc_drive_tx.done
    mov w14, #1    // mov dword [rbx + RTC_DCEP_STAGE], 1
    str w14, [x19, #44]
    mov x0, x19
    call rtc_dcep_send_open
    b rtc_drive_tx.done

rtc_drive_tx.send_init:
    mov w14, #1    // mov dword [rbx + RTC_SCTP_STAGE], 1
    str w14, [x19, #40]
    mov x0, x19
    call rtc_sctp_send_init
    b rtc_drive_tx.done

rtc_drive_tx.retx_f3_init:
// Retransmit Flight 3 (in case server missed it) + SCTP INIT
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    add x1, x19, #1664    // lea rsi, [rbx + RTC_FLIGHT_BUF]
    ldr w2, [x19, #1512]    // mov edx, [rbx + RTC_FLIGHT_LEN]
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    mov x0, x19
    call rtc_sctp_send_init
    b rtc_drive_tx.done

rtc_drive_tx.retx_cookie:
    mov x0, x19
    call rtc_sctp_send_cookie_echo

rtc_drive_tx.done:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// PUBLIC API EXPORTS
// ============================================================================

// ----------------------------------------------------------------------------
// webrtc_create_peer() -> eax = peer_id (0..3, or -1 if full/error)
// ----------------------------------------------------------------------------
webrtc_create_peer:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #48    // [0..15] sa, [16..19] sa_len, [20..35] rand16; 3 pushes=24+8=32, +48=80
// Find free slot
    mov w21, #0
    adrp x22, g_rtc_peers
    add x22, x22, :lo12:g_rtc_peers
webrtc_create_peer.find_slot:
    cmp w21, #4    // cmp r12d, RTC_MAX_PEERS
    b.hs webrtc_create_peer.fail
    // cmp dword [r13 + RTC_ACTIVE], 0
    ldr w14, [x22]
    cbz w14, webrtc_create_peer.got_slot
    add x22, x22, #16384    // add r13, RTC_PEER_SIZE
    add w21, w21, #1
    b webrtc_create_peer.find_slot

webrtc_create_peer.got_slot:
// Zero entire 16 KB slot
    mov x0, x22
    mov w1, #16384    // mov esi, RTC_PEER_SIZE
    call mem_zero

    mov w14, #-1    // mov dword [r13 + RTC_FD], -1
    str w14, [x22, #8]
    str wzr, [x22, #4]    // mov dword [r13 + RTC_STATE], RTC_ST_NEW
    mov w14, #5000    // mov dword [r13 + RTC_LOCAL_SCTP_PORT], 5000
    str w14, [x22, #72]
    mov w14, #5000    // mov dword [r13 + RTC_REMOTE_SCTP_PORT], 5000
    str w14, [x22, #76]

// Create raw UDP socket: socket(AF_INET, SOCK_DGRAM, 0)
    mov w0, #2    // mov edi, AF_INET
    mov w1, #2    // mov esi, SOCK_DGRAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi webrtc_create_peer.fail
    mov w19, w8    // fd
    str w19, [x22, #8]    // mov [r13 + RTC_FD], ebx

// Set O_NONBLOCK
    mov w0, w19
    mov w1, #3    // mov esi, F_GETFL
    mov w2, #0
    call sys_fcntl
    cmp x8, #0
    b.mi webrtc_create_peer.fail_close
    mov w0, w19
    mov w1, #4    // mov esi, F_SETFL
    mov w2, w8
    orr w2, w2, #0x800    // or  edx, O_NONBLOCK
    call sys_fcntl

// Bind to 127.0.0.1:0 (ephemeral port)
    mov w14, #2    // mov word [rsp + 0], AF_INET
    strh w14, [x28]
    strh wzr, [x28, #2]
    movz w14, #0x7f    // 127.0.0.1 network order
    movk w14, #0x100, lsl #16
    str w14, [x28, #4]
    str xzr, [x28, #8]
    mov w0, w19
    mov x1, x28
    mov w2, #16
    call sys_bind
    cmp x8, #0
    b.mi webrtc_create_peer.fail_close

// Discover exact ephemeral UDP port via getsockname(51)
    mov w14, #16
    str w14, [x28, #16]
    mov w0, w19
    mov x1, x28
    add x2, x28, #16
    call rtc_getsockname
    cmp x8, #0
    b.mi webrtc_create_peer.fail_close

    ldr w8, [x28, #4]
    str w8, [x22, #56]    // mov [r13 + RTC_LOCAL_IP], eax
    ldrh w8, [x28, #2]
    rev16 w14, w8    // host byte order
    bfi x8, x14, #0, #16
    str w8, [x22, #60]    // mov [r13 + RTC_LOCAL_PORT], eax

// Generate ICE credentials (ufrag: 4B -> 8 hex, pwd: 12B -> 24 hex)
    add x0, x28, #20
    mov w1, #16
    mov w2, #0
    call sys_getrandom

    add x0, x22, #128    // lea rdi, [r13 + RTC_LOCAL_UFRAG]
    add x1, x28, #20
    mov w2, #4
    call rtc_hex_encode_lower

    add x0, x22, #144    // lea rdi, [r13 + RTC_LOCAL_PWD]
    add x1, x28, #24
    mov w2, #12
    call rtc_hex_encode_lower

// Generate STUN txn id (12B), SDP session id (8B), SCTP vtag & init TSN
    add x0, x22, #280    // lea rdi, [r13 + RTC_STUN_TXID]
    mov w1, #12
    mov w2, #0
    call sys_getrandom

    add x0, x22, #296    // lea rdi, [r13 + RTC_SESS_ID]
    mov w1, #8
    mov w2, #0
    call sys_getrandom
// Keep session id positive 62-bit integer
    ldr x8, [x22, #296]    // mov rax, [r13 + RTC_SESS_ID]
    mov x3, #0x3fffffffffffffff
    and x8, x8, x3
    movz x13, #0xca00
    movk x13, #0x3b9a, lsl #16
    orr x8, x8, x13
    str x8, [x22, #296]    // mov [r13 + RTC_SESS_ID], rax

    add x0, x22, #1600    // lea rdi, [r13 + RTC_LOCAL_VTAG]
    mov w1, #8    // vtag(4) + tx_tsn(4)
    mov w2, #0
    call sys_getrandom
    ldr w14, [x22, #1600]    // or  dword [r13 + RTC_LOCAL_VTAG], 1
    orr w14, w14, #0x1
    str w14, [x22, #1600]

// Default DataChannel label = "data"
    add x0, x22, #304    // lea rdi, [r13 + RTC_CHAN_LABEL]
    adrp x1, rtc_default_label
    add x1, x1, :lo12:rtc_default_label
    mov w2, #4
    call mem_copy
    mov w14, #4    // mov dword [r13 + RTC_CHAN_LABEL_LEN], 4
    str w14, [x22, #368]

// Generate ephemeral X25519 keypair
    add x0, x22, #384    // lea rdi, [r13 + RTC_LOCAL_PRIV]
    mov w1, #32
    mov w2, #0
    call sys_getrandom

    add x0, x22, #416    // lea rdi, [r13 + RTC_LOCAL_PUB]
    add x1, x22, #384    // lea rsi, [r13 + RTC_LOCAL_PRIV]
    call x25519_base

// Build self-signed DER X.509 cert + compute SHA-256 fingerprint
    mov x0, x22
    call rtc_build_self_signed_cert

// Store peer_id and clear per-peer video/SRTP state
    str w21, [x22, #112]    // mov [r13 + RTC_PEER_ID], r12d
    mov w8, w21
    lsl x8, x8, #8    // shl rax, RTC_VID_SHIFT
    adrp x0, g_rtc_vid
    add x0, x0, :lo12:g_rtc_vid
    add x0, x0, x8
    str x0, [x28, #-8]!
    mov w1, #256    // mov esi, RTC_VID_SIZE
    call mem_zero
    ldr x0, [x28], #8
    mov w14, #-1    // mov dword [rdi + VID_RX_MAX_SEQ], -1
    str w14, [x0, #44]

    mov w14, #1    // mov dword [r13 + RTC_ACTIVE], 1
    str w14, [x22]
    mov w8, w21
    b webrtc_create_peer.ret

webrtc_create_peer.fail_close:
    mov w0, w19
    call sys_close
    mov w14, #-1    // mov dword [r13 + RTC_FD], -1
    str w14, [x22, #8]
webrtc_create_peer.fail:
    mov x8, #-1
webrtc_create_peer.ret:
    add x28, x28, #48
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_create_offer(edi=peer_id, rsi=sdp_out, edx=sdp_cap) -> rax = sdp_len
// ----------------------------------------------------------------------------
webrtc_create_offer:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1
    mov w22, w2
    call rtc_get_peer
    cbz x8, webrtc_create_offer.fail
    mov x19, x8
    mov w14, #1    // mov dword [rbx + RTC_IS_OFFERER], 1
    str w14, [x19, #12]
    mov x0, x19
    mov x1, x21
    mov w2, w22
    mov w3, #1    // is_offer = 1 (a=setup:actpass)
    call rtc_format_sdp
    b webrtc_create_offer.ret
webrtc_create_offer.fail:
    mov x8, #-1
webrtc_create_offer.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_create_answer(edi=peer_id, rsi=sdp_out, edx=sdp_cap) -> rax = sdp_len
// ----------------------------------------------------------------------------
webrtc_create_answer:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1
    mov w22, w2
    call rtc_get_peer
    cbz x8, webrtc_create_answer.fail
    mov x19, x8
    str wzr, [x19, #12]    // mov dword [rbx + RTC_IS_OFFERER], 0
    mov x0, x19
    mov x1, x21
    mov w2, w22
    mov w3, #0    // is_offer = 0 (a=setup:active)
    call rtc_format_sdp
    b webrtc_create_answer.ret
webrtc_create_answer.fail:
    mov x8, #-1
webrtc_create_answer.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_set_remote_desc(edi=peer_id, rsi=sdp_ptr, edx=sdp_len) -> eax = 0 ok, -1 err
// Parses remote SDP: ice-ufrag, ice-pwd, fingerprint:sha-256, setup, sctp-port, candidate.
// ----------------------------------------------------------------------------
webrtc_set_remote_desc:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #24    // [0..7] num_tmp, [8..11] fallback_ip, [12..15] fallback_port
// 6 pushes=48+8=56, +24=80 (16B aligned)

    mov x21, x1    // sdp_ptr
    mov w22, w2    // sdp_len
    call rtc_get_peer
    cbz x8, webrtc_set_remote_desc.fail
    mov x19, x8    // peer

    str wzr, [x28, #8]    // fallback_ip
    str wzr, [x28, #12]    // fallback_port
    str wzr, [x19, #576]    // mov dword [rbx + RTC_HAS_REMOTE_FP], 0
    str wzr, [x19, #208]    // mov dword [rbx + RTC_REMOTE_UFRAG_LEN], 0
    str wzr, [x19, #276]    // mov dword [rbx + RTC_REMOTE_PWD_LEN], 0
    str wzr, [x19, #64]    // mov dword [rbx + RTC_REMOTE_IP], 0
    str wzr, [x19, #68]    // mov dword [rbx + RTC_REMOTE_PORT], 0
    str wzr, [x19, #80]    // mov dword [rbx + RTC_REMOTE_SETUP], 0

    mov w23, #0    // pos = 0
webrtc_set_remote_desc.line_lp:
    cmp x23, x22
    b.hs webrtc_set_remote_desc.parse_done
// Find end of line (\r or \n)
    mov x24, x23    // line_start
webrtc_set_remote_desc.find_eol:
    cmp x23, x22
    b.hs webrtc_set_remote_desc.eol_found
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #10
    b.eq webrtc_set_remote_desc.eol_found
    and w14, w8, #0xff
    cmp w14, #13
    b.eq webrtc_set_remote_desc.eol_found
    add x23, x23, #1
    b webrtc_set_remote_desc.find_eol
webrtc_set_remote_desc.eol_found:
    mov x20, x23
    sub x20, x20, x24    // rbp = line_len
// Skip \r and \n for next iteration
webrtc_set_remote_desc.skip_nl:
    cmp x23, x22
    b.hs webrtc_set_remote_desc.process_line
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #10
    b.eq webrtc_set_remote_desc.sn_inc
    and w14, w8, #0xff
    cmp w14, #13
    b.eq webrtc_set_remote_desc.sn_inc
    b webrtc_set_remote_desc.process_line
webrtc_set_remote_desc.sn_inc:
    add x23, x23, #1
    b webrtc_set_remote_desc.skip_nl

webrtc_set_remote_desc.process_line:
// Line is at [r12 + r15], len = rbp
// 1. "a=ice-ufrag:" (12B)
    cmp x20, #12
    b.ls webrtc_set_remote_desc.chk_pwd
    add x0, x21, x24
    adrp x1, sdp_k_ufrag
    add x1, x1, :lo12:sdp_k_ufrag
    mov w2, #12
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_pwd
    sub x3, x20, #12
    cmp x3, #31
    b.ls webrtc_set_remote_desc.uf_len
    mov w3, #31
webrtc_set_remote_desc.uf_len:
    str w3, [x19, #208]    // mov [rbx + RTC_REMOTE_UFRAG_LEN], ecx
    add x0, x19, #176    // lea rdi, [rbx + RTC_REMOTE_UFRAG]
    add x1, x21, x24
    add x1, x1, #12
    mov x2, x3
    call mem_copy
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.chk_pwd:
// 2. "a=ice-pwd:" (10B)
    cmp x20, #10
    b.ls webrtc_set_remote_desc.chk_fp
    add x0, x21, x24
    adrp x1, sdp_k_pwd
    add x1, x1, :lo12:sdp_k_pwd
    mov w2, #10
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_fp
    sub x3, x20, #10
    cmp x3, #63
    b.ls webrtc_set_remote_desc.pw_len
    mov w3, #63
webrtc_set_remote_desc.pw_len:
    str w3, [x19, #276]    // mov [rbx + RTC_REMOTE_PWD_LEN], ecx
    add x0, x19, #212    // lea rdi, [rbx + RTC_REMOTE_PWD]
    add x1, x21, x24
    add x1, x1, #10
    mov x2, x3
    call mem_copy
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.chk_fp:
// 3. "a=fingerprint:sha-256 " (22B)
    cmp x20, #22
    b.ls webrtc_set_remote_desc.chk_setup
    add x0, x21, x24
    adrp x1, sdp_k_fp
    add x1, x1, :lo12:sdp_k_fp
    mov w2, #22
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_setup
    add x0, x21, x24
    add x0, x0, #22
    sub x1, x20, #22
    add x2, x19, #544    // lea rdx, [rbx + RTC_REMOTE_FP]
    call rtc_parse_fp
    cmp w8, #0
    b.mi webrtc_set_remote_desc.fail
    mov w14, #1    // mov dword [rbx + RTC_HAS_REMOTE_FP], 1
    str w14, [x19, #576]
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.chk_setup:
// 4. "a=setup:" (8B)
    cmp x20, #8
    b.ls webrtc_set_remote_desc.chk_sctp
    add x0, x21, x24
    adrp x1, sdp_k_setup
    add x1, x1, :lo12:sdp_k_setup
    mov w2, #8
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_setup_end
    sub x3, x20, #8
    cmp x3, #7
    b.lo webrtc_set_remote_desc.chk_s_act
    add x0, x21, x24
    add x0, x0, #8
    adrp x1, sdp_v_actpass
    add x1, x1, :lo12:sdp_v_actpass
    mov w2, #7
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_s_pas
    mov w14, #3    // mov dword [rbx + RTC_REMOTE_SETUP], 3
    str w14, [x19, #80]
    b webrtc_set_remote_desc.line_lp
webrtc_set_remote_desc.chk_s_pas:
    add x0, x21, x24
    add x0, x0, #8
    adrp x1, sdp_v_passive
    add x1, x1, :lo12:sdp_v_passive
    mov w2, #7
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_s_act
    mov w14, #2    // mov dword [rbx + RTC_REMOTE_SETUP], 2
    str w14, [x19, #80]
    b webrtc_set_remote_desc.line_lp
webrtc_set_remote_desc.chk_s_act:
    sub x3, x20, #8
    cmp x3, #6
    b.lo webrtc_set_remote_desc.line_lp
    add x0, x21, x24
    add x0, x0, #8
    adrp x1, sdp_v_active
    add x1, x1, :lo12:sdp_v_active
    mov w2, #6
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.line_lp
    mov w14, #1    // mov dword [rbx + RTC_REMOTE_SETUP], 1
    str w14, [x19, #80]
    b webrtc_set_remote_desc.line_lp
webrtc_set_remote_desc.chk_setup_end:

webrtc_set_remote_desc.chk_sctp:
// 5. "a=sctp-port:" (12B)
    cmp x20, #12
    b.ls webrtc_set_remote_desc.chk_cand
    add x0, x21, x24
    adrp x1, sdp_k_sctp
    add x1, x1, :lo12:sdp_k_sctp
    mov w2, #12
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_cand
    add x0, x21, x24
    add x0, x0, #12
    sub x1, x20, #12
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    cmp w8, #0
    b.le webrtc_set_remote_desc.line_lp
    mov w13, #65535
    cmp w8, w13
    b.hi webrtc_set_remote_desc.line_lp
    str w8, [x19, #76]    // mov [rbx + RTC_REMOTE_SCTP_PORT], eax
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.chk_cand:
// 6. "a=candidate:" (12B): foundation comp proto prio ip port typ ...
    cmp x20, #12
    b.ls webrtc_set_remote_desc.chk_mapp
    add x0, x21, x24
    adrp x1, sdp_k_cand
    add x1, x1, :lo12:sdp_k_cand
    mov w2, #12
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_mapp

// Skip 4 space-separated tokens to reach token 4 (IP) and token 5 (port)
    add x4, x21, x24    // cur
    add x4, x4, #12
    add x5, x21, x24
    add x5, x5, x20    // end
    mov w3, #0    // tokens skipped = 0
webrtc_set_remote_desc.cand_tok:
    cmp w3, #4
    b.eq webrtc_set_remote_desc.cand_ip
// Skip non-space
webrtc_set_remote_desc.ct_ns:
    cmp x4, x5
    b.hs webrtc_set_remote_desc.line_lp
    ldrb w14, [x4]
    cmp w14, #32
    b.eq webrtc_set_remote_desc.ct_sp
    add x4, x4, #1
    b webrtc_set_remote_desc.ct_ns
// Skip space
webrtc_set_remote_desc.ct_sp:
    cmp x4, x5
    b.hs webrtc_set_remote_desc.line_lp
    ldrb w14, [x4]
    cmp w14, #32
    b.ne webrtc_set_remote_desc.ct_next
    add x4, x4, #1
    b webrtc_set_remote_desc.ct_sp
webrtc_set_remote_desc.ct_next:
    add w3, w3, #1
    b webrtc_set_remote_desc.cand_tok

webrtc_set_remote_desc.cand_ip:
// Token 4 = IPv4
    mov x0, x4
webrtc_set_remote_desc.ci_end:
    cmp x4, x5
    b.hs webrtc_set_remote_desc.line_lp
    ldrb w14, [x4]
    cmp w14, #32
    b.eq webrtc_set_remote_desc.ci_parse
    add x4, x4, #1
    b webrtc_set_remote_desc.ci_end
webrtc_set_remote_desc.ci_parse:
    mov x1, x4
    sub x1, x1, x0
    add x2, x19, #64    // lea rdx, [rbx + RTC_REMOTE_IP]
    stp x5, x4, [x28, #-16]!
    call rtc_parse_ipv4
    ldp x5, x4, [x28], #16
    cmp w8, #0
    b.mi webrtc_set_remote_desc.line_lp
// Skip spaces before port
webrtc_set_remote_desc.cp_sp:
    cmp x4, x5
    b.hs webrtc_set_remote_desc.line_lp
    ldrb w14, [x4]
    cmp w14, #32
    b.ne webrtc_set_remote_desc.cp_parse
    add x4, x4, #1
    b webrtc_set_remote_desc.cp_sp
webrtc_set_remote_desc.cp_parse:
    mov x0, x4
    mov x1, x5
    sub x1, x1, x4
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    cmp w8, #0
    b.le webrtc_set_remote_desc.line_lp
    mov w13, #65535
    cmp w8, w13
    b.hi webrtc_set_remote_desc.line_lp
    str w8, [x19, #68]    // mov [rbx + RTC_REMOTE_PORT], eax
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.chk_mapp:
// Fallback: "m=application <port>" (14B)
    cmp x20, #14
    b.ls webrtc_set_remote_desc.chk_conn
    add x0, x21, x24
    adrp x1, sdp_k_mapp
    add x1, x1, :lo12:sdp_k_mapp
    mov w2, #14
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_conn
    add x0, x21, x24
    add x0, x0, #14
    sub x1, x20, #14
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    cmp w8, #0
    b.le webrtc_set_remote_desc.line_lp
    mov w13, #65535
    cmp w8, w13
    b.hi webrtc_set_remote_desc.line_lp
    str w8, [x28, #12]
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.chk_conn:
// Fallback: "c=IN IP4 <ip>" (9B)
    cmp x20, #9
    b.ls webrtc_set_remote_desc.chk_mvid
    add x0, x21, x24
    adrp x1, sdp_k_conn
    add x1, x1, :lo12:sdp_k_conn
    mov w2, #9
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.chk_mvid
    add x0, x21, x24
    add x0, x0, #9
    sub x1, x20, #9
    add x2, x28, #8
    call rtc_parse_ipv4
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.chk_mvid:
// Video track: "m=video " (8B) or "a=rtpmap:96 VP8" (15B)
    cmp x20, #8
    b.lo webrtc_set_remote_desc.line_lp
    add x0, x21, x24
    adrp x1, sdp_k_mvid
    add x1, x1, :lo12:sdp_k_mvid
    mov w2, #8
    call str_casecmp
    cbz x8, webrtc_set_remote_desc.got_vid_sdp
    cmp x20, #15
    b.lo webrtc_set_remote_desc.line_lp
    add x0, x21, x24
    adrp x1, sdp_k_rtpmap96
    add x1, x1, :lo12:sdp_k_rtpmap96
    mov w2, #15
    call str_casecmp
    cbnz x8, webrtc_set_remote_desc.line_lp
webrtc_set_remote_desc.got_vid_sdp:
    mov w14, #1    // mov dword [rbx + RTC_VIDEO_EN], 1
    str w14, [x19, #116]
    ldr w8, [x19, #112]    // mov eax, [rbx + RTC_PEER_ID]
    lsl x8, x8, #8    // shl rax, RTC_VID_SHIFT
    adrp x3, g_rtc_vid
    add x3, x3, :lo12:g_rtc_vid
    mov w14, #1    // mov dword [rcx + rax + VID_REMOTE_VIDEO], 1
    add x16, x3, x8
    str w14, [x16, #4]
    b webrtc_set_remote_desc.line_lp

webrtc_set_remote_desc.parse_done:
// Apply fallback IP/port if no a=candidate was provided
    // cmp dword [rbx + RTC_REMOTE_IP], 0
    ldr w14, [x19, #64]
    cbnz w14, webrtc_set_remote_desc.chk_fb_port
    ldr w8, [x28, #8]
    str w8, [x19, #64]    // mov [rbx + RTC_REMOTE_IP], eax
webrtc_set_remote_desc.chk_fb_port:
    // cmp dword [rbx + RTC_REMOTE_PORT], 0
    ldr w14, [x19, #68]
    cbnz w14, webrtc_set_remote_desc.validate
    ldr w8, [x28, #12]
    str w8, [x19, #68]    // mov [rbx + RTC_REMOTE_PORT], eax

webrtc_set_remote_desc.validate:
// Mandatory fields: SHA-256 fingerprint, IP, port, ice-ufrag, ice-pwd
    ldr w14, [x19, #576]    // cmp dword [rbx + RTC_HAS_REMOTE_FP], 1
    cmp w14, #1
    b.ne webrtc_set_remote_desc.fail
    // cmp dword [rbx + RTC_REMOTE_IP], 0
    ldr w14, [x19, #64]
    cbz w14, webrtc_set_remote_desc.fail
    // cmp dword [rbx + RTC_REMOTE_PORT], 0
    ldr w14, [x19, #68]
    cbz w14, webrtc_set_remote_desc.fail
    // cmp dword [rbx + RTC_REMOTE_UFRAG_LEN], 0
    ldr w14, [x19, #208]
    cbz w14, webrtc_set_remote_desc.fail
    // cmp dword [rbx + RTC_REMOTE_PWD_LEN], 0
    ldr w14, [x19, #276]
    cbz w14, webrtc_set_remote_desc.fail

// Build remote sockaddr_in
    mov w14, #2    // mov word [rbx + RTC_REMOTE_SA + 0], AF_INET
    strh w14, [x19, #96]
    ldr w8, [x19, #68]    // mov eax, [rbx + RTC_REMOTE_PORT]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x19, #98]    // mov [rbx + RTC_REMOTE_SA + 2], ax
    ldr w8, [x19, #64]    // mov eax, [rbx + RTC_REMOTE_IP]
    str w8, [x19, #100]    // mov [rbx + RTC_REMOTE_SA + 4], eax
    str xzr, [x19, #104]    // mov qword [rbx + RTC_REMOTE_SA + 8], 0

// Determine DTLS role (client vs server)
    ldr w8, [x19, #80]    // mov eax, [rbx + RTC_REMOTE_SETUP]
    cmp w8, #1    // remote is active -> we are passive server
    b.eq webrtc_set_remote_desc.role_server
    cmp w8, #2    // remote is passive -> we are active client
    b.eq webrtc_set_remote_desc.role_client
// remote is actpass (or unset): if we did NOT create offer -> we are active client
    // cmp dword [rbx + RTC_IS_OFFERER], 0
    ldr w14, [x19, #12]
    cbz w14, webrtc_set_remote_desc.role_client
// Tie-break if both actpass: compare fingerprints
    add x0, x19, #512    // lea rdi, [rbx + RTC_LOCAL_FP]
    add x1, x19, #544    // lea rsi, [rbx + RTC_REMOTE_FP]
    mov w2, #32
    call mem_cmp
    cmp x8, #0
    b.gt webrtc_set_remote_desc.role_client
webrtc_set_remote_desc.role_server:
    str wzr, [x19, #16]    // mov dword [rbx + RTC_IS_DTLS_CLIENT], 0
    b webrtc_set_remote_desc.role_ok
webrtc_set_remote_desc.role_client:
    mov w14, #1    // mov dword [rbx + RTC_IS_DTLS_CLIENT], 1
    str w14, [x19, #16]
webrtc_set_remote_desc.role_ok:
    mov w14, #1    // mov dword [rbx + RTC_REMOTE_SET], 1
    str w14, [x19, #20]
    mov w14, #1    // mov dword [rbx + RTC_STATE], RTC_ST_CONNECTING
    str w14, [x19, #4]
    str xzr, [x19, #88]    // mov qword [rbx + RTC_LAST_TX_US], 0
    mov w8, #0
    b webrtc_set_remote_desc.ret

webrtc_set_remote_desc.fail:
    mov x8, #-1
webrtc_set_remote_desc.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// webrtc_create_channel(edi=peer_id, rsi=label_ptr, edx=label_len) -> eax = chan_id
// ----------------------------------------------------------------------------
webrtc_create_channel:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1
    mov w22, w2
    call rtc_get_peer
    cbz x8, webrtc_create_channel.fail
    mov x19, x8

    cbz x21, webrtc_create_channel.no_label
    cbz w22, webrtc_create_channel.no_label
    cmp w22, #63
    b.ls webrtc_create_channel.lb_ok
    mov w22, #63
webrtc_create_channel.lb_ok:
    add x0, x19, #304    // lea rdi, [rbx + RTC_CHAN_LABEL]
    mov x1, x21
    mov w2, w22
    call mem_copy
    add x16, x19, x22    // mov byte [rbx + RTC_CHAN_LABEL + r13], 0
    strb wzr, [x16, #304]
    str w22, [x19, #368]    // mov [rbx + RTC_CHAN_LABEL_LEN], r13d
webrtc_create_channel.no_label:
    ldr w8, [x19, #52]    // mov eax, [rbx + RTC_CHAN_COUNT]
    ldr w14, [x19, #52]    // inc dword [rbx + RTC_CHAN_COUNT]
    add w14, w14, #1
    str w14, [x19, #52]
    b webrtc_create_channel.ret
webrtc_create_channel.fail:
    mov x8, #-1
webrtc_create_channel.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_connect_step(edi=peer_id, esi=timeout_ms) -> eax (1=open, 0=handshaking, -1=err)
// ----------------------------------------------------------------------------
webrtc_connect_step:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #16    // [0..7] struct pollfd; 3 pushes=24+8=32, +16=48 (16B aligned)

    mov w21, w1    // timeout_ms
    call rtc_get_peer
    cbz x8, webrtc_connect_step.fail
    mov x19, x8

    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_OPEN
    cmp w14, #2
    b.eq webrtc_connect_step.is_open
    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    cmp w14, #3
    b.eq webrtc_connect_step.fail
    ldr w14, [x19, #20]    // cmp dword [rbx + RTC_REMOTE_SET], 1
    cmp w14, #1
    b.ne webrtc_connect_step.fail

// Compute deadline_us = now_us + timeout_ms * 1000
    call sys_now_us
    sxtw x3, w21
    cmp x3, #0
    b.pl webrtc_connect_step.tm_pos
    mov w3, #0
webrtc_connect_step.tm_pos:
    mov x13, #1000
    mul x3, x3, x13
    add x22, x8, x3    // r13 = deadline_us

webrtc_connect_step.step_loop:
// 1. Drive TX / retransmits
    mov x0, x19
    call rtc_drive_tx

// 2. Drain & process all ready UDP packets
    mov x0, x19
    call rtc_process_udp_rx
    cmp w8, #0
    b.mi webrtc_connect_step.fail

// 3. Check if DataChannel is now OPEN
    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_OPEN
    cmp w14, #2
    b.eq webrtc_connect_step.is_open
    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    cmp w14, #3
    b.eq webrtc_connect_step.fail

// If RX triggered an immediate TX (LAST_TX_US == 0), loop right away!
    // cmp qword [rbx + RTC_LAST_TX_US], 0
    ldr x14, [x19, #88]
    cbz x14, webrtc_connect_step.step_loop

// 4. Check deadline
    call sys_now_us
    cmp x8, x22
    b.hs webrtc_connect_step.handshaking

// Wait up to min(remaining_ms, 20) in poll(fd, POLLIN)
    mov x3, x22
    sub x3, x3, x8
    add x3, x3, #999
    mov w2, #0
    mov x8, x3
    mov w4, #1000
    udiv x12, x8, x4    // rax = rem_ms
    msub x2, x12, x4, x8
    mov x8, x12
    cmp x8, #20
    b.ls webrtc_connect_step.poll_now
    mov w8, #20
webrtc_connect_step.poll_now:
    ldr w3, [x19, #8]    // mov ecx, [rbx + RTC_FD]
    str w3, [x28]
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]
    mov x0, x28
    mov w1, #1
    mov w2, w8
    call sys_poll
    b webrtc_connect_step.step_loop

webrtc_connect_step.is_open:
    mov w8, #1
    b webrtc_connect_step.ret
webrtc_connect_step.handshaking:
    mov w8, #0
    b webrtc_connect_step.ret
webrtc_connect_step.fail:
    mov x8, #-1
webrtc_connect_step.ret:
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_send(edi=peer_id, rsi=data_ptr, edx=data_len) -> eax = 0 ok, -1 err
// ----------------------------------------------------------------------------
webrtc_send:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1
    mov w22, w2
    call rtc_get_peer
    cbz x8, webrtc_send.fail
    mov x19, x8
    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_OPEN
    cmp w14, #2
    b.ne webrtc_send.fail
    cbz x21, webrtc_send.fail

    mov x0, x19
    mov x1, x21
    mov w2, w22
    mov w3, #51    // mov ecx, SCTP_PPID_STRING
    call rtc_sctp_send_data
    b webrtc_send.ret
webrtc_send.fail:
    mov x8, #-1
webrtc_send.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_recv(edi=peer_id, rsi=buf_out, edx=buf_cap, ecx=timeout_ms) -> rax = bytes or 0 or -1
// ----------------------------------------------------------------------------
webrtc_recv:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16    // [0..7] pollfd; 5 pushes=40+8=48, +16=64 (16B aligned)

    mov x21, x1    // buf_out
    mov w22, w2    // buf_cap
    mov w23, w3    // timeout_ms
    call rtc_get_peer
    cbz x8, webrtc_recv.fail
    mov x19, x8

// Fast path: message already queued in RX ring
    mov x0, x19
    mov x1, x21
    mov w2, w22
    call rtc_rxq_pop
    cbnz x8, webrtc_recv.ret

    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    cmp w14, #3
    b.eq webrtc_recv.fail

// Compute deadline_us
    call sys_now_us
    sxtw x3, w23
    cmp x3, #0
    b.pl webrtc_recv.tm_ok
    mov w3, #0
webrtc_recv.tm_ok:
    mov x13, #1000
    mul x3, x3, x13
    add x24, x8, x3    // deadline_us

webrtc_recv.recv_lp:
    mov x0, x19
    call rtc_process_udp_rx
    cmp w8, #0
    b.mi webrtc_recv.fail

    mov x0, x19
    mov x1, x21
    mov w2, w22
    call rtc_rxq_pop
    cbnz x8, webrtc_recv.ret

    call sys_now_us
    cmp x8, x24
    b.hs webrtc_recv.timeout

    mov x3, x24
    sub x3, x3, x8
    add x3, x3, #999
    mov w2, #0
    mov x8, x3
    mov w4, #1000
    udiv x12, x8, x4
    msub x2, x12, x4, x8
    mov x8, x12
    cmp x8, #50
    b.ls webrtc_recv.do_poll
    mov w8, #50
webrtc_recv.do_poll:
    ldr w3, [x19, #8]    // mov ecx, [rbx + RTC_FD]
    str w3, [x28]
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]
    mov x0, x28
    mov w1, #1
    mov w2, w8
    call sys_poll
    b webrtc_recv.recv_lp

webrtc_recv.timeout:
    mov w8, #0
    b webrtc_recv.ret
webrtc_recv.fail:
    mov x8, #-1
webrtc_recv.ret:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_get_state(edi=peer_id) -> eax (0=new, 1=connecting, 2=open, 3=closed)
// ----------------------------------------------------------------------------
webrtc_get_state:
    cmp w0, #4    // cmp edi, RTC_MAX_PEERS
    b.hs webrtc_get_state.closed
    mov w8, w0
    lsl x8, x8, #14    // shl rax, RTC_PEER_SHIFT
    adrp x3, g_rtc_peers
    add x3, x3, :lo12:g_rtc_peers
    add x8, x8, x3
    ldr w14, [x8]    // cmp dword [rax + RTC_ACTIVE], 1
    cmp w14, #1
    b.ne webrtc_get_state.closed
    ldr w8, [x8, #4]    // mov eax, [rax + RTC_STATE]
    return
webrtc_get_state.closed:
    mov w8, #3    // mov eax, RTC_ST_CLOSED
    return

// ----------------------------------------------------------------------------
// webrtc_close(edi=peer_id)
// ----------------------------------------------------------------------------
webrtc_close:
    str x19, [x28, #-8]!
    call rtc_get_peer
    cbz x8, webrtc_close.done
    mov x19, x8
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    cmp w0, #0
    b.lt webrtc_close.mark
    call sys_close
    mov w14, #-1    // mov dword [rbx + RTC_FD], -1
    str w14, [x19, #8]
webrtc_close.mark:
    ldr w8, [x19, #112]    // mov eax, [rbx + RTC_PEER_ID]
    lsl x8, x8, #8    // shl rax, RTC_VID_SHIFT
    adrp x0, g_rtc_vid
    add x0, x0, :lo12:g_rtc_vid
    add x0, x0, x8
    mov w1, #256    // mov esi, RTC_VID_SIZE
    call mem_zero
    mov w14, #3    // mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    str w14, [x19, #4]
    str wzr, [x19]    // mov dword [rbx + RTC_ACTIVE], 0
webrtc_close.done:
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 7: DTLS-SRTP Exporter (RFC 5705/8446/7714) & RTP/VP8 Video Track
// ============================================================================

// Internal: rtc_get_vid(rdi=peer) -> rax = RtcVideo*
rtc_get_vid:
    ldr w8, [x0, #112]    // mov eax, [rdi + RTC_PEER_ID]
    lsl x8, x8, #8    // shl rax, RTC_VID_SHIFT
    adrp x3, g_rtc_vid
    add x3, x3, :lo12:g_rtc_vid
    add x8, x8, x3
    return

// Internal: rtc_srtp_kdf(rdi=mkey16, rsi=msalt12, rdx=skey16_out, rcx=ssalt12_out)
// RFC 3711 Section 4.3.1 / RFC 7714 Section 13 SRTP AES-128-GCM session key & salt KDF (r=0).
rtc_srtp_kdf:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32    // [0..15] iv16, [16..31] tmp16 (3 pushes+ret=32, +32=64)
    mov x19, x0    // mkey16
    mov x21, x2    // skey16_out
    mov x22, x3    // ssalt12_out

// iv16 = msalt12 || 0x00000000
    ldr x8, [x1]
    str x8, [x28]
    ldr w8, [x1, #8]
    str w8, [x28, #8]
    str wzr, [x28, #12]

// Label 0x00 (SRTP encryption key, 16B): AES-128-ECB(mkey, iv)
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call aes128_ecb_block

// Label 0x02 (SRTP salt, 12B): iv[7] ^= 0x02; AES-128-ECB(mkey, iv)[0..11]
    ldrb w14, [x28, #7]
    eor w14, w14, #0x2
    strb w14, [x28, #7]
    mov x0, x19
    mov x1, x28
    add x2, x28, #16
    call aes128_ecb_block

    ldr x8, [x28, #16]
    str x8, [x22]
    ldr w8, [x28, #24]
    str w8, [x22, #8]

    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_dtls_derive_srtp_keys(rdi=peer, rsi=th_sfin32)
// RFC 8446 Section 7.5 + RFC 5764 + RFC 7714 Section 14.2 ("EXTRACTOR-dtls_srtp", 56B).
rtc_dtls_derive_srtp_keys:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #128    // [0..31] exp_master, [32..63] derived_srtp, [64..119] km56
    mov x19, x0
    mov x21, x1    // th_sfin32

    mov x0, x19
    call rtc_get_vid
    mov x22, x8    // vid

// 1. exp_master = HKDF-Expand-Label(master_secret, "exp master", th_sfin32, 32)
    add x0, x19, #1120    // lea rdi, [rbx + RTC_MASTER_SECRET]
    adrp x1, rtc_lbl_exp_master
    add x1, x1, :lo12:rtc_lbl_exp_master
    mov w2, #10
    mov x3, x21
    mov w4, #32
    mov x5, x28
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// 2. derived_srtp = HKDF-Expand-Label(exp_master, "EXTRACTOR-dtls_srtp", SHA256(""), 32)
    mov x0, x28
    adrp x1, rtc_lbl_dtls_srtp
    add x1, x1, :lo12:rtc_lbl_dtls_srtp
    mov w2, #19
    adrp x3, rtc_sha256_empty
    add x3, x3, :lo12:rtc_sha256_empty
    mov w4, #32
    add x5, x28, #32
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// 3. km[56] = HKDF-Expand-Label(derived_srtp, "exporter", SHA256(""), 56)
//    km[0..15]=c_mkey, km[16..31]=s_mkey, km[32..43]=c_msalt, km[44..55]=s_msalt
    add x0, x28, #32
    adrp x1, rtc_lbl_exporter
    add x1, x1, :lo12:rtc_lbl_exporter
    mov w2, #8
    adrp x3, rtc_sha256_empty
    add x3, x3, :lo12:rtc_sha256_empty
    mov w4, #32
    add x5, x28, #64
    sub x28, x28, #16
    mov x14, #56
    str x14, [x28]
    call hkdf_expand_label
    add x28, x28, #16

// 4. Derive client & server SRTP AES-128-GCM session keys & salts
    add x0, x28, #64    // client master key
    add x1, x28, #96    // client master salt
    add x2, x22, #128    // lea rdx, [r13 + VID_C_SRTP_KEY]
    add x3, x22, #144    // lea rcx, [r13 + VID_C_SRTP_SALT]
    call rtc_srtp_kdf

    add x0, x28, #80    // server master key
    add x1, x28, #108    // server master salt
    add x2, x22, #160    // lea rdx, [r13 + VID_S_SRTP_KEY]
    add x3, x22, #176    // lea rcx, [r13 + VID_S_SRTP_SALT]
    call rtc_srtp_kdf

    mov w14, #1    // mov dword [r13 + VID_SRTP_ACTIVE], 1
    str w14, [x22, #16]

    add x28, x28, #128
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: rtc_srtp_build_iv(rdi=iv12_out, rsi=salt12, edx=ssrc_be, ecx=roc_host, r8d=seq_be16)
// RFC 7714 Section 8.1: IV = (0x0000 || SSRC_BE || ROC_BE || SEQ_BE) XOR salt12
rtc_srtp_build_iv:
    ldr x8, [x1]
    str x8, [x0]
    ldr w8, [x1, #8]
    str w8, [x0, #8]
    ldr w14, [x0, #2]    // bytes 2..5 = SSRC (BE)
    eor w14, w14, w2
    str w14, [x0, #2]
    mov w8, w3
    rev w8, w8
    ldr w14, [x0, #6]    // bytes 6..9 = ROC (BE)
    eor w14, w14, w8
    str w14, [x0, #6]
    ldrh w14, [x0, #10]    // bytes 10..11 = SEQ (BE)
    eor w14, w14, w4
    strh w14, [x0, #10]
    return

// Internal: rtc_handle_srtp(rdi=peer, rsi=pkt, edx=pkt_len)
// Decrypts & authenticates RFC 7714 SRTP AES-128-GCM packet (fail-closed!),
// parses RFC 7741 VP8 payload descriptor, and reassembles complete VP8 frames.
rtc_handle_srtp:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #2456    // [0..11] iv12, [16] hdr_len(d), [20] seq_host(d), [24] ts_host(d)
// [28] marker(d), [32] pkt_roc(d), [36] pt_len(d), [48..2447] pt_buf
// 6 pushes+ret=56, +2456=2512 (16B aligned)

    mov x19, x0    // peer
    mov x21, x1    // pkt
    mov w22, w2    // pkt_len

    mov x0, x19
    call rtc_get_vid
    mov x23, x8    // vid

    ldr w14, [x23, #16]    // cmp dword [r14 + VID_SRTP_ACTIVE], 1
    cmp w14, #1
    b.ne rtc_handle_srtp.done
// Minimum: 12B RTP hdr + 1B VP8 desc + 16B GCM tag = 29B
    cmp w22, #29
    b.lo rtc_handle_srtp.auth_fail
    cmp w22, #2400    // cmp r13d, RTC_IO_MAX
    b.hi rtc_handle_srtp.auth_fail

// Check RTP v2 and payload type 96 (VP8)
    ldrb w8, [x21]
    mov w3, w8
    lsr w3, w3, #6
    cmp w3, #2
    b.ne rtc_handle_srtp.done
    ldrb w3, [x21, #1]
    mov w2, w3
    lsr w2, w2, #7
    str w2, [x28, #28]    // marker M
    and w3, w3, #0x7f
    cmp w3, #96    // cmp ecx, RTC_RTP_PT_VP8
    b.ne rtc_handle_srtp.done

// Compute RTP header length (12 + 4*CC + optional extension)
    mov w3, w8
    and w3, w3, #0xf
    lsl w3, w3, #2
    add w3, w3, #12
    tst w8, #0x10    // X extension bit?
    b.eq rtc_handle_srtp.hdr_ok
    add w2, w3, #4
    cmp w2, w22
    b.hi rtc_handle_srtp.auth_fail
    add x16, x21, x3
    ldrh w2, [x16, #2]
    rev16 w14, w2
    bfi x2, x14, #0, #16
    lsl w2, w2, #2
    add w3, w3, w2
    add w3, w3, #4
rtc_handle_srtp.hdr_ok:
    add w8, w3, #17    // hdr_len + >=1B payload + 16B tag
    cmp w8, w22
    b.hi rtc_handle_srtp.auth_fail
    str w3, [x28, #16]    // hdr_len

    mov w8, w22
    sub w8, w8, w3
    sub w8, w8, #16
    str w8, [x28, #36]    // pt_len

// Extract SEQ (BE & host), TS (host), SSRC (BE)
    ldrh w4, [x21, #2]    // seq_be16
    mov w8, w4
    rev16 w14, w8
    bfi x8, x14, #0, #16
    str w8, [x28, #20]    // seq_host
    ldr w2, [x21, #4]
    rev w2, w2
    str w2, [x28, #24]    // ts_host
    ldr w2, [x21, #8]    // ssrc_be

// Determine pkt_roc (handle 16-bit sequence wraparound cleanly)
    ldr w3, [x23, #40]    // mov ecx, [r14 + VID_RX_ROC]
    ldr w20, [x23, #44]    // mov ebp, [r14 + VID_RX_MAX_SEQ]
    cmp w20, #0
    b.lt rtc_handle_srtp.roc_ok
    cmp w20, #61440
    b.lo rtc_handle_srtp.roc_ok
    cmp w8, #4096
    b.hs rtc_handle_srtp.roc_ok
    add w3, w3, #1    // wrapped seq -> roc + 1
rtc_handle_srtp.roc_ok:
    str w3, [x28, #32]    // pkt_roc

// Select RX SRTP key & salt (client receives server_write; server receives client_write)
    ldr w14, [x19, #16]    // cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    cmp w14, #1
    b.eq rtc_handle_srtp.rx_srv_keys
    add x24, x23, #128    // lea r15, [r14 + VID_C_SRTP_KEY]
    add x1, x23, #144    // lea rsi, [r14 + VID_C_SRTP_SALT]
    b rtc_handle_srtp.build_iv
rtc_handle_srtp.rx_srv_keys:
    add x24, x23, #160    // lea r15, [r14 + VID_S_SRTP_KEY]
    add x1, x23, #176    // lea rsi, [r14 + VID_S_SRTP_SALT]
rtc_handle_srtp.build_iv:
    mov x0, x28    // iv12_out
// rsi=salt12, edx=ssrc_be, ecx=pkt_roc, r8d=seq_be16
    call rtc_srtp_build_iv

// Decrypt & authenticate with AES-128-GCM (AAD = RTP header)
    ldr w3, [x28, #16]    // hdr_len
    ldr w5, [x28, #36]    // ct_len = pt_len
    add x4, x21, x3    // ct
    add x9, x4, x5    // tag16_in
    add x8, x28, #48    // pt_out
    mov x0, x24    // rx_key16
    mov x1, x28    // iv12
    mov x2, x21    // aad = RTP header
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call aes128_gcm_decrypt
    add x28, x28, #16
    cmp x8, #0
    b.mi rtc_handle_srtp.auth_fail

// Authentication succeeded!
    ldr w14, [x23, #88]    // inc dword [r14 + VID_SRTP_AUTH_OK]
    add w14, w14, #1
    str w14, [x23, #88]
    ldr w14, [x23, #84]    // inc dword [r14 + VID_RX_PKTS]
    add w14, w14, #1
    str w14, [x23, #84]

// Commit ROC & max_seq
    ldr w8, [x28, #32]
    ldr w15, [x23, #40]    // cmp eax, [r14 + VID_RX_ROC]
    cmp w8, w15
    b.ls rtc_handle_srtp.upd_max_seq
    str w8, [x23, #40]    // mov [r14 + VID_RX_ROC], eax
    ldr w8, [x28, #20]
    str w8, [x23, #44]    // mov [r14 + VID_RX_MAX_SEQ], eax
    b rtc_handle_srtp.parse_vp8
rtc_handle_srtp.upd_max_seq:
    ldr w8, [x28, #20]
    ldr w15, [x23, #44]    // cmp eax, [r14 + VID_RX_MAX_SEQ]
    cmp w8, w15
    b.le rtc_handle_srtp.parse_vp8
    str w8, [x23, #44]    // mov [r14 + VID_RX_MAX_SEQ], eax

rtc_handle_srtp.parse_vp8:
// Parse RFC 7741 VP8 Payload Descriptor at [rsp + 48], len = [rsp + 36]
    add x24, x28, #48
    ldr w22, [x28, #36]    // pt_len
    ldrb w8, [x24]    // desc0
    mov w3, w8
    lsr w3, w3, #4
    and w3, w3, #0x1    // s_bit = start of VP8 partition 0
    mov w2, #1    // desc_len = 1
    tst w8, #0x80    // X extension bit?
    b.eq rtc_handle_srtp.vp8_desc_ok
    cmp w2, w22
    b.hs rtc_handle_srtp.done
    ldrb w4, [x24, #1]    // ext byte (I, L, T, K)
    add w2, w2, #1
    tst w4, #0x80    // I (PictureID)
    b.eq rtc_handle_srtp.chk_l
    cmp w2, w22
    b.hs rtc_handle_srtp.done
    ldrb w14, [x24, x2]    // M (15-bit PictureID)
    tst w14, #0x80
    b.eq rtc_handle_srtp.pid_7
    add w2, w2, #2
    b rtc_handle_srtp.chk_l
rtc_handle_srtp.pid_7:
    add w2, w2, #1
rtc_handle_srtp.chk_l:
    tst w4, #0x40    // L (TL0PICIDX)
    b.eq rtc_handle_srtp.chk_tk
    add w2, w2, #1
rtc_handle_srtp.chk_tk:
    tst w4, #0x30    // T or K
    b.eq rtc_handle_srtp.vp8_desc_ok
    add w2, w2, #1
rtc_handle_srtp.vp8_desc_ok:
    cmp w2, w22
    b.hs rtc_handle_srtp.done
    sub w22, w22, w2    // r13d = vp8_payload_len
    add x24, x24, x2    // r15 = vp8_payload_ptr

// Reassemble VP8 frame into g_rtc_vid_asm[peer_id]
    ldr w8, [x19, #112]    // mov eax, [rbx + RTC_PEER_ID]
    lsl x8, x8, #17    // shl rax, RTC_VID_BUF_SHIFT
    adrp x20, g_rtc_vid_asm
    add x20, x20, :lo12:g_rtc_vid_asm
    add x20, x20, x8    // asm_buf

    cbz w3, rtc_handle_srtp.asm_cont
// S=1: start of new VP8 frame
    mov w14, #1    // mov dword [r14 + VID_ASM_ACTIVE], 1
    str w14, [x23, #48]
    str wzr, [x23, #52]    // mov dword [r14 + VID_ASM_LEN], 0
    ldr w8, [x28, #24]
    str w8, [x23, #56]    // mov [r14 + VID_ASM_TS], eax
    ldr w8, [x28, #20]
    str w8, [x23, #60]    // mov [r14 + VID_ASM_LAST_SEQ], eax
    b rtc_handle_srtp.asm_copy

rtc_handle_srtp.asm_cont:
    ldr w14, [x23, #48]    // cmp dword [r14 + VID_ASM_ACTIVE], 1
    cmp w14, #1
    b.ne rtc_handle_srtp.done
    ldr w8, [x28, #24]
    ldr w15, [x23, #56]    // cmp eax, [r14 + VID_ASM_TS]
    cmp w8, w15
    b.ne rtc_handle_srtp.asm_abort
    ldr w8, [x23, #60]    // mov eax, [r14 + VID_ASM_LAST_SEQ]
    add w8, w8, #1
    and w8, w8, #0xffff
    ldr w15, [x28, #20]
    cmp w8, w15
    b.ne rtc_handle_srtp.asm_abort
    str w8, [x23, #60]    // mov [r14 + VID_ASM_LAST_SEQ], eax

rtc_handle_srtp.asm_copy:
    ldr w8, [x23, #52]    // mov eax, [r14 + VID_ASM_LEN]
    add w3, w8, w22
    cmp w3, #131072    // cmp ecx, RTC_VID_FRAME_MAX
    b.hi rtc_handle_srtp.asm_abort
    add x0, x20, x8
    mov x1, x24
    mov w2, w22
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    str w3, [x23, #52]    // mov [r14 + VID_ASM_LEN], ecx

// Final RTP packet of frame (Marker M=1)?
    ldr w14, [x28, #28]
    cmp w14, #1
    b.ne rtc_handle_srtp.done

// Publish complete frame to g_rtc_vid_rdy[peer_id]
    ldr w8, [x19, #112]    // mov eax, [rbx + RTC_PEER_ID]
    lsl x8, x8, #17    // shl rax, RTC_VID_BUF_SHIFT
    adrp x0, g_rtc_vid_rdy
    add x0, x0, :lo12:g_rtc_vid_rdy
    add x0, x0, x8
    mov x1, x20
    mov w2, w3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    str w3, [x23, #68]    // mov [r14 + VID_READY_LEN], ecx
    str w3, [x23, #96]    // mov [r14 + VID_LAST_VP8_BYTES], ecx
    mov w14, #1    // mov dword [r14 + VID_HAS_READY], 1
    str w14, [x23, #64]
    str wzr, [x23, #48]    // mov dword [r14 + VID_ASM_ACTIVE], 0
    b rtc_handle_srtp.done

rtc_handle_srtp.asm_abort:
    str wzr, [x23, #48]    // mov dword [r14 + VID_ASM_ACTIVE], 0
    b rtc_handle_srtp.done

rtc_handle_srtp.auth_fail:
    ldr w14, [x23, #92]    // inc dword [r14 + VID_SRTP_AUTH_FAIL]
    add w14, w14, #1
    str w14, [x23, #92]
    mov w14, #1    // mov dword [r14 + VID_LAST_AUTH_ERR], 1
    str w14, [x23, #20]

rtc_handle_srtp.done:
    add x28, x28, #2456
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// ============================================================================
// PUBLIC VIDEO / SRTP API EXPORTS
// ============================================================================

// ----------------------------------------------------------------------------
// webrtc_enable_video(edi=peer_id, esi=w, edx=h) -> eax (0 ok, -1 err)
// ----------------------------------------------------------------------------
webrtc_enable_video:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #16
    mov w21, w1    // w
    mov w22, w2    // h
    call rtc_get_peer
    cbz x8, webrtc_enable_video.fail
    mov x19, x8
    cmp w21, #1
    b.lt webrtc_enable_video.fail
    cmp w22, #1
    b.lt webrtc_enable_video.fail
    cmp w21, #4096
    b.gt webrtc_enable_video.fail
    cmp w22, #4096
    b.gt webrtc_enable_video.fail

    mov w14, #1    // mov dword [rbx + RTC_VIDEO_EN], 1
    str w14, [x19, #116]
    mov x0, x19
    call rtc_get_vid
    mov x0, x8
    mov w14, #1    // mov dword [rdi + VID_ENABLED], 1
    str w14, [x0]
    str w21, [x0, #8]    // mov [rdi + VID_WIDTH], r12d
    str w22, [x0, #12]    // mov [rdi + VID_HEIGHT], r13d

// Initialize random SSRC, starting SEQ=1, TS=90000
    // cmp dword [rdi + VID_TX_SSRC], 0
    ldr w14, [x0, #24]
    cbnz w14, webrtc_enable_video.ssrc_ok
    str x0, [x28, #-8]!
    add x0, x0, #24    // lea rdi, [rdi + VID_TX_SSRC]
    mov w1, #4
    mov w2, #0
    call sys_getrandom
    ldr x0, [x28], #8
    ldr w14, [x0, #24]    // or  dword [rdi + VID_TX_SSRC], 1
    orr w14, w14, #0x1
    str w14, [x0, #24]
    mov w14, #1    // mov dword [rdi + VID_TX_SEQ], 1
    str w14, [x0, #28]
    movz w14, #0x5f90    // mov dword [rdi + VID_TX_TS], 90000
    movk w14, #0x1, lsl #16
    str w14, [x0, #36]
webrtc_enable_video.ssrc_ok:
    mov w8, #0
    b webrtc_enable_video.ret
webrtc_enable_video.fail:
    mov w8, #-1
webrtc_enable_video.ret:
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_send_video_frame(edi=peer_id, rsi=bgra_pixels, edx=w, ecx=h) -> eax (bytes sent > 0, or <= 0 err)
// Encodes BGRA frame via vp8_encode_keyframe, chunks into RFC 7741 VP8/RTP packets,
// encrypts & authenticates each packet with RFC 7714 SRTP AES-128-GCM, and sends via UDP.
// ----------------------------------------------------------------------------
webrtc_send_video_frame:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #1256    // [0..11] iv12, [16] vp8_len(d), [20] offset(d), [24] total_sent(d)
// [28] chunk_len(d), [32] w(d), [36] h(d), [48..1247] pt_buf (1200B)
// 6 pushes+ret=56, +1256=1312 (16B aligned)

    mov x21, x1    // bgra_pixels
    str w2, [x28, #32]    // w
    str w3, [x28, #36]    // h
    call rtc_get_peer
    cbz x8, webrtc_send_video_frame.fail
    mov x19, x8    // peer

    cbz x21, webrtc_send_video_frame.fail
    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    cmp w14, #3
    b.eq webrtc_send_video_frame.fail

    mov x0, x19
    call rtc_get_vid
    mov x22, x8    // vid
    ldr w14, [x22, #16]    // cmp dword [r13 + VID_SRTP_ACTIVE], 1
    cmp w14, #1
    b.ne webrtc_send_video_frame.fail

// Ensure TX SSRC is initialized even if caller didn't explicitly call webrtc_enable_video
    // cmp dword [r13 + VID_TX_SSRC], 0
    ldr w14, [x22, #24]
    cbnz w14, webrtc_send_video_frame.enc_frame
    add x0, x22, #24    // lea rdi, [r13 + VID_TX_SSRC]
    mov w1, #4
    mov w2, #0
    call sys_getrandom
    ldr w14, [x22, #24]    // or  dword [r13 + VID_TX_SSRC], 1
    orr w14, w14, #0x1
    str w14, [x22, #24]
    mov w14, #1    // mov dword [r13 + VID_TX_SEQ], 1
    str w14, [x22, #28]
    movz w14, #0x5f90    // mov dword [r13 + VID_TX_TS], 90000
    movk w14, #0x1, lsl #16
    str w14, [x22, #36]

webrtc_send_video_frame.enc_frame:
// 1. Encode BGRA frame into RFC 6386 VP8 keyframe in g_rtc_vid_tx
    mov x0, x21
    ldr w1, [x28, #32]
    ldr w2, [x28, #36]
    adrp x3, g_rtc_vid_tx
    add x3, x3, :lo12:g_rtc_vid_tx
    mov w4, #0x20000    // mov r8d, RTC_VID_FRAME_MAX
    call vp8_encode_keyframe
    cmp x8, #0
    b.le webrtc_send_video_frame.fail
    str w8, [x28, #16]    // vp8_len
    str w8, [x22, #96]    // mov [r13 + VID_LAST_VP8_BYTES], eax

// Advance 90 kHz timestamp by 3000 ticks (30 fps)
    ldr w14, [x22, #36]    // add dword [r13 + VID_TX_TS], 3000
    add w14, w14, #3000
    str w14, [x22, #36]
    str wzr, [x28, #20]    // offset = 0
    str wzr, [x28, #24]    // total_sent = 0

// Select TX SRTP key (r14) & salt (r15)
    ldr w14, [x19, #16]    // cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    cmp w14, #1
    b.eq webrtc_send_video_frame.tx_cli_keys
    add x23, x22, #160    // lea r14, [r13 + VID_S_SRTP_KEY]
    add x24, x22, #176    // lea r15, [r13 + VID_S_SRTP_SALT]
    b webrtc_send_video_frame.pkt_loop
webrtc_send_video_frame.tx_cli_keys:
    add x23, x22, #128    // lea r14, [r13 + VID_C_SRTP_KEY]
    add x24, x22, #144    // lea r15, [r13 + VID_C_SRTP_SALT]

webrtc_send_video_frame.pkt_loop:
    ldr w8, [x28, #16]    // vp8_len
    ldr w15, [x28, #20]    // rem
    subs w8, w8, w15
    b.le webrtc_send_video_frame.sent_all
    mov w3, #1150    // mov ecx, RTC_RTP_MTU_CHUNK
    cmp w8, w3
    b.ls webrtc_send_video_frame.chunk_ok
    mov w8, w3
webrtc_send_video_frame.chunk_ok:
    str w8, [x28, #28]    // chunk_len

// Build 12-byte RTP header in RTC_TX_BUF (rbp)
    add x20, x19, #8192    // lea rbp, [rbx + RTC_TX_BUF]
    add x20, x20, #3232
    mov w14, #128    // V=2, P=0, X=0, CC=0
    strb w14, [x20]
    mov w14, #96    // mov dl, RTC_RTP_PT_VP8  ; PT=96 (VP8)
    bfi x2, x14, #0, #8
    ldr w3, [x28, #20]
    add w3, w3, w8
    ldr w15, [x28, #16]    // final packet of frame?
    cmp w3, w15
    b.lo webrtc_send_video_frame.not_last
    orr w14, w2, #0x80    // RTP Marker M=1
    bfi x2, x14, #0, #8
webrtc_send_video_frame.not_last:
    strb w2, [x20, #1]

    ldr w8, [x22, #28]    // mov eax, [r13 + VID_TX_SEQ]
    mov w3, w8
    rev16 w14, w3
    bfi x3, x14, #0, #16
    strh w3, [x20, #2]    // SEQ (BE)

    ldr w8, [x22, #36]    // mov eax, [r13 + VID_TX_TS]
    rev w8, w8
    str w8, [x20, #4]    // TS (BE)

    ldr w8, [x22, #24]    // mov eax, [r13 + VID_TX_SSRC]
    rev w8, w8
    str w8, [x20, #8]    // SSRC (BE)

// Build plaintext [1B RFC 7741 VP8 descriptor][chunk_bytes] at [rsp + 48]
    strb wzr, [x28, #48]    // continuation packet (S=0, PID=0)
    ldr w14, [x28, #20]
    cbnz w14, webrtc_send_video_frame.desc_ok
    mov w14, #16    // start of VP8 partition 0 (S=1, PID=0)
    strb w14, [x28, #48]
webrtc_send_video_frame.desc_ok:
    add x0, x28, #49
    adrp x1, g_rtc_vid_tx
    add x1, x1, :lo12:g_rtc_vid_tx
    ldr w8, [x28, #20]
    add x1, x1, x8
    ldr w2, [x28, #28]
    call mem_copy

// Build 12-byte RFC 7714 SRTP IV
    mov x0, x28    // iv12_out
    mov x1, x24    // tx_salt12
    ldr w2, [x20, #8]    // ssrc_be
    ldr w3, [x22, #32]    // mov ecx, [r13 + VID_TX_ROC]  ; tx_roc
    ldrh w4, [x20, #2]    // seq_be16
    call rtc_srtp_build_iv

// AES-128-GCM encrypt payload with 12B RTP header as AAD
    ldr w5, [x28, #28]
    add w5, w5, #1    // pt_len = 1 + chunk_len
    add x8, x20, #12    // ct_out
    add x9, x20, x5    // tag16_out
    add x9, x9, #12
    mov x0, x23    // tx_key16
    mov x1, x28    // iv12
    mov x2, x20    // aad = 12B RTP header
    mov w3, #12
    add x4, x28, #48    // pt
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call aes128_gcm_encrypt
    add x28, x28, #16

// Send wire SRTP packet: 12 + (1 + chunk_len) + 16 bytes
    ldr w2, [x28, #28]
    add w2, w2, #29
    str x2, [x28, #-8]!
    ldr w0, [x19, #8]    // mov edi, [rbx + RTC_FD]
    mov x1, x20
    mov w3, #0
    add x4, x19, #96    // lea r8, [rbx + RTC_REMOTE_SA]
    mov w5, #16
    call sys_sendto
    ldr x2, [x28], #8
    cmp x8, #0
    b.mi webrtc_send_video_frame.fail

    ldr w14, [x28, #24]    // total_sent += wire_len
    add w14, w14, w2
    str w14, [x28, #24]
    ldr w14, [x22, #80]    // inc dword [r13 + VID_TX_PKTS]
    add w14, w14, #1
    str w14, [x22, #80]

// Increment 16-bit RTP sequence number (and ROC on wrap)
    ldr w8, [x22, #28]    // mov eax, [r13 + VID_TX_SEQ]
    add w8, w8, #1
    ands w8, w8, #0xffff
    str w8, [x22, #28]    // mov [r13 + VID_TX_SEQ], eax
    b.ne webrtc_send_video_frame.no_roc_wrap
    ldr w14, [x22, #32]    // inc dword [r13 + VID_TX_ROC]
    add w14, w14, #1
    str w14, [x22, #32]
webrtc_send_video_frame.no_roc_wrap:
    ldr w8, [x28, #28]
    ldr w14, [x28, #20]
    add w14, w14, w8
    str w14, [x28, #20]
    b webrtc_send_video_frame.pkt_loop

webrtc_send_video_frame.sent_all:
    ldr w14, [x22, #72]    // inc dword [r13 + VID_TX_FRAMES]
    add w14, w14, #1
    str w14, [x22, #72]
    ldr w8, [x28, #24]
    b webrtc_send_video_frame.ret

webrtc_send_video_frame.fail:
    mov w8, #-1
webrtc_send_video_frame.ret:
    add x28, x28, #1256
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// webrtc_recv_video_frame(edi=peer_id, rsi=out_img_asset_ptr) -> eax
// Returns: 1 if complete new frame decrypted & decoded into out_img_asset_ptr,
//          0 if no complete frame yet, -1 on SRTP auth failure / error.
// ----------------------------------------------------------------------------
webrtc_recv_video_frame:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1    // out_img_asset_ptr
    call rtc_get_peer
    cbz x8, webrtc_recv_video_frame.fail
    mov x19, x8

    cbz x21, webrtc_recv_video_frame.fail
    ldr w14, [x19, #4]    // cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    cmp w14, #3
    b.eq webrtc_recv_video_frame.fail

    mov x0, x19
    call rtc_get_vid
    mov x22, x8    // vid
    ldr w14, [x22, #16]    // cmp dword [r13 + VID_SRTP_ACTIVE], 1
    cmp w14, #1
    b.ne webrtc_recv_video_frame.fail

// Drain UDP packets if no completed frame is buffered yet
    // cmp dword [r13 + VID_HAS_READY], 0
    ldr w14, [x22, #64]
    cbnz w14, webrtc_recv_video_frame.have_frame
    mov x0, x19
    call rtc_process_udp_rx
    cmp w8, #0
    b.mi webrtc_recv_video_frame.fail

// Fail-closed on SRTP authentication failure!
    // cmp dword [r13 + VID_LAST_AUTH_ERR], 0
    ldr w14, [x22, #20]
    cbz w14, webrtc_recv_video_frame.chk_ready
    str wzr, [x22, #20]    // mov dword [r13 + VID_LAST_AUTH_ERR], 0
    b webrtc_recv_video_frame.fail

webrtc_recv_video_frame.chk_ready:
    // cmp dword [r13 + VID_HAS_READY], 0
    ldr w14, [x22, #64]
    cbz w14, webrtc_recv_video_frame.none_yet

webrtc_recv_video_frame.have_frame:
    str wzr, [x22, #64]    // mov dword [r13 + VID_HAS_READY], 0
    ldr w8, [x19, #112]    // mov eax, [rbx + RTC_PEER_ID]
    lsl x8, x8, #17    // shl rax, RTC_VID_BUF_SHIFT
    adrp x0, g_rtc_vid_rdy
    add x0, x0, :lo12:g_rtc_vid_rdy
    add x0, x0, x8
    ldr w1, [x22, #68]    // mov esi, [r13 + VID_READY_LEN]
    mov x2, x21
    call vp8_decode_frame
    cmp x8, #0
    b.mi webrtc_recv_video_frame.fail

    ldr w14, [x22, #76]    // inc dword [r13 + VID_RX_FRAMES]
    add w14, w14, #1
    str w14, [x22, #76]
    mov w8, #1
    b webrtc_recv_video_frame.ret

webrtc_recv_video_frame.none_yet:
    mov w8, #0
    b webrtc_recv_video_frame.ret

webrtc_recv_video_frame.fail:
    mov w8, #-1
webrtc_recv_video_frame.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// webrtc_get_srtp_stats(edi=peer_id, rsi=out_stats_32b) -> eax (0 ok, -1 err)
// [0]=tx_frames, [4]=rx_frames, [8]=tx_pkts, [12]=rx_pkts,
// [16]=srtp_auth_ok, [20]=srtp_auth_fail, [24]=last_vp8_bytes, [28]=srtp_active
// ----------------------------------------------------------------------------
webrtc_get_srtp_stats:
    cbz x1, webrtc_get_srtp_stats.fail
    str x1, [x28, #-8]!
    call rtc_get_peer
    ldr x1, [x28], #8
    cbz x8, webrtc_get_srtp_stats.fail
    ldr w3, [x8, #112]    // mov ecx, [rax + RTC_PEER_ID]
    lsl x3, x3, #8    // shl rcx, RTC_VID_SHIFT
    adrp x2, g_rtc_vid
    add x2, x2, :lo12:g_rtc_vid
    add x2, x2, x3

    ldr w8, [x2, #72]    // mov eax, [rdx + VID_TX_FRAMES]
    str w8, [x1]
    ldr w8, [x2, #76]    // mov eax, [rdx + VID_RX_FRAMES]
    str w8, [x1, #4]
    ldr w8, [x2, #80]    // mov eax, [rdx + VID_TX_PKTS]
    str w8, [x1, #8]
    ldr w8, [x2, #84]    // mov eax, [rdx + VID_RX_PKTS]
    str w8, [x1, #12]
    ldr w8, [x2, #88]    // mov eax, [rdx + VID_SRTP_AUTH_OK]
    str w8, [x1, #16]
    ldr w8, [x2, #92]    // mov eax, [rdx + VID_SRTP_AUTH_FAIL]
    str w8, [x1, #20]
    ldr w8, [x2, #96]    // mov eax, [rdx + VID_LAST_VP8_BYTES]
    str w8, [x1, #24]
    ldr w8, [x2, #16]    // mov eax, [rdx + VID_SRTP_ACTIVE]
    str w8, [x1, #28]
    mov w8, #0
    return
webrtc_get_srtp_stats.fail:
    mov w8, #-1
    return
