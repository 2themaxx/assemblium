; src/net/webrtc.asm - Pure x86-64 NASM WebRTC DataChannel Engine
; Implements:
;   - Raw Linux UDP socket + ephemeral port discovery via getsockname(51)
;   - RFC 4566 / RFC 8841 SDP Offer/Answer generation & parsing
;   - RFC 5389 / RFC 8489 STUN Binding Request/Response + ICE connectivity checks
;     (USERNAME, PRIORITY, MESSAGE-INTEGRITY-SHA256, FINGERPRINT CRC-32 ^ 0x5354554E)
;   - DTLS 1.3 over UDP with X25519 ECDHE, HKDF-SHA256, AES-128-GCM record protection,
;     ephemeral self-signed DER X.509 certificate, and fail-closed SHA-256 fingerprint check
;   - RFC 4960 SCTP over DTLS (CRC32c Castagnoli, INIT/INIT_ACK/COOKIE_ECHO/COOKIE_ACK,
;     DATA, SACK) + RFC 8832 DCEP (DATA_CHANNEL_OPEN / DATA_CHANNEL_ACK)
; Zero C, zero libc, zero external libraries. System V AMD64 ABI.

%include "syscall.inc"
%include "abi.inc"

extern sys_socket, sys_bind, sys_sendto, sys_recvfrom, sys_poll, sys_close
extern sys_fcntl, sys_getrandom, sys_now_us
extern mem_copy, mem_zero, mem_cmp
extern str_casecmp, u64_to_dec, dec_to_i64
extern sha256_init, sha256_update, sha256_final, sha256_oneshot
extern hmac_sha256, hkdf_extract, hkdf_expand_label
extern x25519_base, x25519_scalarmult
extern aes128_ecb_block, aes128_gcm_encrypt, aes128_gcm_decrypt
extern crc32_compute
extern vp8_encode_keyframe, vp8_decode_frame

; ============================================================================
; Constants & RtcPeer Struct Layout (16384 bytes per slot, 4 slots in .bss)
; ============================================================================
%define SYS_getsockname         51
%define RTC_MAX_PEERS           4
%define RTC_PEER_SHIFT          14
%define RTC_PEER_SIZE           16384
%define RTC_MSG_DONTWAIT        0x40
%define RTC_RETX_US             25000       ; 25 ms retransmit interval

; Peer states (webrtc_get_state)
%define RTC_ST_NEW              0
%define RTC_ST_CONNECTING       1
%define RTC_ST_OPEN             2
%define RTC_ST_CLOSED           3

; STUN constants (RFC 5389 / RFC 8489)
%define STUN_MAGIC_COOKIE       0x2112A442
%define STUN_FP_XOR             0x5354554E
%define STUN_BIND_REQ           0x0001
%define STUN_BIND_RESP          0x0101

; DTLS record content types
%define DTLS_CT_ALERT           21
%define DTLS_CT_HANDSHAKE       22
%define DTLS_CT_APPDATA         23

; DTLS handshake message types
%define DTLS_HT_CLIENT_HELLO    1
%define DTLS_HT_SERVER_HELLO    2
%define DTLS_HT_CERTIFICATE     11
%define DTLS_HT_FINISHED        20

; SCTP chunk types & WebRTC PPIDs
%define SCTP_CHUNK_DATA         0
%define SCTP_CHUNK_INIT         1
%define SCTP_CHUNK_INIT_ACK     2
%define SCTP_CHUNK_SACK         3
%define SCTP_CHUNK_COOKIE_ECHO  10
%define SCTP_CHUNK_COOKIE_ACK   11

%define SCTP_PPID_DCEP          50
%define SCTP_PPID_STRING        51
%define SCTP_PPID_BINARY        53

%define DCEP_ACK                0x02
%define DCEP_OPEN               0x03

; RtcPeer offsets
%define RTC_ACTIVE              0       ; dword
%define RTC_STATE               4       ; dword (0..3)
%define RTC_FD                  8       ; dword
%define RTC_IS_OFFERER          12      ; dword
%define RTC_IS_DTLS_CLIENT      16      ; dword
%define RTC_REMOTE_SET          20      ; dword
%define RTC_ICE_STAGE           24      ; dword (0=init, 1=sent, 2=connected)
%define RTC_ICE_GOT_REQ         28      ; dword
%define RTC_ICE_GOT_RESP        32      ; dword
%define RTC_DTLS_STAGE          36      ; dword (0=init, 1=f1_sent, 2=f2_sent, 3=done)
%define RTC_SCTP_STAGE          40      ; dword (0=init, 1=init_sent, 2=cookie, 3=est)
%define RTC_DCEP_STAGE          44      ; dword (0=init, 1=open_sent, 2=open)
%define RTC_FP_VERIFIED         48      ; dword
%define RTC_CHAN_COUNT          52      ; dword
%define RTC_LOCAL_IP            56      ; dword (network byte order)
%define RTC_LOCAL_PORT          60      ; dword (host byte order)
%define RTC_REMOTE_IP           64      ; dword (network byte order)
%define RTC_REMOTE_PORT         68      ; dword (host byte order)
%define RTC_LOCAL_SCTP_PORT     72      ; dword (5000)
%define RTC_REMOTE_SCTP_PORT    76      ; dword (5000)
%define RTC_REMOTE_SETUP        80      ; dword (1=active, 2=passive, 3=actpass)
%define RTC_ERR_CODE            84      ; dword
%define RTC_LAST_TX_US          88      ; qword
%define RTC_REMOTE_SA           96      ; 16 bytes (sockaddr_in)
%define RTC_PEER_ID             112     ; dword (0..3)
%define RTC_VIDEO_EN            116     ; dword (1 if video enabled or negotiated)

; DTLS-SRTP / RTP / VP8 Video Constants & Per-Peer Control Struct (256B in .bss)
%define RTC_VID_SHIFT           8
%define RTC_VID_SIZE            256
%define RTC_VID_BUF_SHIFT       17
%define RTC_VID_FRAME_MAX       131072  ; 128 KB max VP8 keyframe
%define RTC_RTP_MTU_CHUNK       1150    ; VP8 payload bytes per RTP packet
%define RTC_RTP_PT_VP8          96

%define VID_ENABLED             0       ; dword
%define VID_REMOTE_VIDEO        4       ; dword
%define VID_WIDTH               8       ; dword
%define VID_HEIGHT              12      ; dword
%define VID_SRTP_ACTIVE         16      ; dword
%define VID_LAST_AUTH_ERR       20      ; dword
%define VID_TX_SSRC             24      ; dword (host byte order)
%define VID_TX_SEQ              28      ; dword (16-bit RTP seq)
%define VID_TX_ROC              32      ; dword (32-bit SRTP rollover counter)
%define VID_TX_TS               36      ; dword (90 kHz RTP timestamp)
%define VID_RX_ROC              40      ; dword
%define VID_RX_MAX_SEQ          44      ; dword (-1 if unset)
%define VID_ASM_ACTIVE          48      ; dword
%define VID_ASM_LEN             52      ; dword
%define VID_ASM_TS              56      ; dword
%define VID_ASM_LAST_SEQ        60      ; dword
%define VID_HAS_READY           64      ; dword
%define VID_READY_LEN           68      ; dword
%define VID_TX_FRAMES           72      ; dword
%define VID_RX_FRAMES           76      ; dword
%define VID_TX_PKTS             80      ; dword
%define VID_RX_PKTS             84      ; dword
%define VID_SRTP_AUTH_OK        88      ; dword
%define VID_SRTP_AUTH_FAIL      92      ; dword
%define VID_LAST_VP8_BYTES      96      ; dword
%define VID_C_SRTP_KEY          128     ; 16 bytes
%define VID_C_SRTP_SALT         144     ; 12 bytes
%define VID_S_SRTP_KEY          160     ; 16 bytes
%define VID_S_SRTP_SALT         176     ; 12 bytes

; ICE credentials & STUN (128..383)
%define RTC_LOCAL_UFRAG         128     ; 16 bytes (8 hex + NUL)
%define RTC_LOCAL_PWD           144     ; 32 bytes (24 hex + NUL)
%define RTC_REMOTE_UFRAG        176     ; 32 bytes
%define RTC_REMOTE_UFRAG_LEN    208     ; dword
%define RTC_REMOTE_PWD          212     ; 64 bytes
%define RTC_REMOTE_PWD_LEN      276     ; dword
%define RTC_STUN_TXID           280     ; 12 bytes
%define RTC_SESS_ID             296     ; qword
%define RTC_CHAN_LABEL          304     ; 64 bytes
%define RTC_CHAN_LABEL_LEN      368     ; dword

; X25519 + DER Cert + SHA-256 Fingerprints (384..1023)
%define RTC_LOCAL_PRIV          384     ; 32 bytes
%define RTC_LOCAL_PUB           416     ; 32 bytes
%define RTC_PEER_PUB            448     ; 32 bytes
%define RTC_SHARED_SECRET       480     ; 32 bytes
%define RTC_LOCAL_FP            512     ; 32 bytes
%define RTC_REMOTE_FP           544     ; 32 bytes
%define RTC_HAS_REMOTE_FP       576     ; dword
%define RTC_LOCAL_CERT_LEN      580     ; dword
%define RTC_LOCAL_CERT          584     ; 384 bytes

; DTLS Keys & Transcript (1024..1599)
%define RTC_HS_SECRET           1024    ; 32 bytes
%define RTC_C_HS_SECRET         1056    ; 32 bytes
%define RTC_S_HS_SECRET         1088    ; 32 bytes
%define RTC_MASTER_SECRET       1120    ; 32 bytes
%define RTC_C_AP_SECRET         1152    ; 32 bytes
%define RTC_S_AP_SECRET         1184    ; 32 bytes
%define RTC_C_HS_KEY            1216    ; 16 bytes
%define RTC_C_HS_IV             1232    ; 12 bytes
%define RTC_S_HS_KEY            1248    ; 16 bytes
%define RTC_S_HS_IV             1264    ; 12 bytes
%define RTC_C_AP_KEY            1280    ; 16 bytes
%define RTC_C_AP_IV             1296    ; 12 bytes
%define RTC_S_AP_KEY            1312    ; 16 bytes
%define RTC_S_AP_IV             1328    ; 12 bytes
%define RTC_TX_SEQ_E0           1344    ; qword
%define RTC_TX_SEQ_E1           1352    ; qword
%define RTC_TX_SEQ_E2           1360    ; qword
%define RTC_TRANSCRIPT          1368    ; 112 bytes (SHA256_CTX_SIZE)
%define RTC_TH_AFTER_SFIN       1480    ; 32 bytes
%define RTC_FLIGHT_LEN          1512    ; dword
%define RTC_CLIENT_RAND         1520    ; 32 bytes
%define RTC_SERVER_RAND         1552    ; 32 bytes

; SCTP State (1600..1663)
%define RTC_LOCAL_VTAG          1600    ; dword
%define RTC_PEER_VTAG           1604    ; dword
%define RTC_TX_TSN              1608    ; dword
%define RTC_RX_TSN              1612    ; dword
%define RTC_TX_SSN              1616    ; word
%define RTC_COOKIE_LEN          1620    ; dword
%define RTC_COOKIE              1624    ; 32 bytes

; Buffers inside 16 KB RtcPeer slot
%define RTC_FLIGHT_BUF          1664    ; 1536 bytes
%define RTC_RXQ_HEAD            3200    ; dword
%define RTC_RXQ_TAIL            3204    ; dword
%define RTC_RXQ_CNT             3208    ; dword
%define RTC_RXQ_LENS            3212    ; 4 * dword
%define RTC_RXQ_DATA            3232    ; 4 * 2048 = 8192 bytes
%define RTC_RXQ_CAP             4
%define RTC_RXQ_MSG_MAX         2048
%define RTC_TX_BUF              11424   ; 2432 bytes
%define RTC_RX_BUF              13856   ; 2432 bytes
%define RTC_IO_MAX              2400

; ============================================================================
; Read-only data
; ============================================================================
section .rodata

rtc_hex_lo:         db "0123456789abcdef"
rtc_hex_hi:         db "0123456789ABCDEF"

; SHA-256("")
rtc_sha256_empty:
    db 0xe3, 0xb0, 0xc4, 0x42, 0x98, 0xfc, 0x1c, 0x14
    db 0x9a, 0xfb, 0xf4, 0xc8, 0x99, 0x6f, 0xb9, 0x24
    db 0x27, 0xae, 0x41, 0xe4, 0x64, 0x9b, 0x93, 0x4c
    db 0xa4, 0x95, 0x99, 0x1b, 0x78, 0x52, 0xb8, 0x55

rtc_zero32:
    times 32 db 0

; HKDF labels (RFC 8446 / RFC 9147)
rtc_lbl_derived:    db "derived"
rtc_lbl_c_hs:       db "c hs traffic"
rtc_lbl_s_hs:       db "s hs traffic"
rtc_lbl_c_ap:       db "c ap traffic"
rtc_lbl_s_ap:       db "s ap traffic"
rtc_lbl_key:        db "key"
rtc_lbl_iv:         db "iv"
rtc_lbl_finished:   db "finished"
rtc_lbl_exp_master: db "exp master"
rtc_lbl_dtls_srtp:  db "EXTRACTOR-dtls_srtp"
rtc_lbl_exporter:   db "exporter"

; Default DataChannel label
rtc_default_label:  db "data"

; SDP template fragments
sdp_p1:     db "v=0", 13, 10, "o=- "
SDP_P1_LEN  equ $ - sdp_p1
sdp_p2:     db " 2 IN IP4 127.0.0.1", 13, 10, "s=-", 13, 10, "t=0 0", 13, 10
            db "a=group:BUNDLE 0", 13, 10, "m=application "
SDP_P2_LEN  equ $ - sdp_p2
sdp_p2_vid: db " 2 IN IP4 127.0.0.1", 13, 10, "s=-", 13, 10, "t=0 0", 13, 10
            db "a=group:BUNDLE 0 1", 13, 10, "m=application "
SDP_P2_VID_LEN equ $ - sdp_p2_vid
sdp_p3:     db " UDP/DTLS/SCTP webrtc-datachannel", 13, 10
            db "c=IN IP4 127.0.0.1", 13, 10, "a=mid:0", 13, 10, "a=ice-ufrag:"
SDP_P3_LEN  equ $ - sdp_p3
sdp_p4:     db 13, 10, "a=ice-pwd:"
SDP_P4_LEN  equ $ - sdp_p4
sdp_p5:     db 13, 10, "a=fingerprint:sha-256 "
SDP_P5_LEN  equ $ - sdp_p5
sdp_p6_off: db 13, 10, "a=setup:actpass", 13, 10, "a=sctp-port:5000", 13, 10
            db "a=max-message-size:65536", 13, 10
            db "a=candidate:1 1 udp 2122260223 127.0.0.1 "
SDP_P6_OFF_LEN equ $ - sdp_p6_off
sdp_p6_ans: db 13, 10, "a=setup:active", 13, 10, "a=sctp-port:5000", 13, 10
            db "a=max-message-size:65536", 13, 10
            db "a=candidate:1 1 udp 2122260223 127.0.0.1 "
SDP_P6_ANS_LEN equ $ - sdp_p6_ans
sdp_p7:     db " typ host", 13, 10
SDP_P7_LEN  equ $ - sdp_p7
sdp_p8_vid: db "m=video 9 UDP/TLS/RTP/SAVPF 96", 13, 10
            db "c=IN IP4 127.0.0.1", 13, 10
            db "a=mid:1", 13, 10
            db "a=rtpmap:96 VP8/90000", 13, 10
            db "a=sendrecv", 13, 10
SDP_P8_VID_LEN equ $ - sdp_p8_vid

; SDP line prefixes for parser
sdp_k_ufrag:    db "a=ice-ufrag:"
sdp_k_pwd:      db "a=ice-pwd:"
sdp_k_fp:       db "a=fingerprint:sha-256 "
sdp_k_setup:    db "a=setup:"
sdp_k_sctp:     db "a=sctp-port:"
sdp_k_cand:     db "a=candidate:"
sdp_k_mapp:     db "m=application "
sdp_k_conn:     db "c=IN IP4 "
sdp_k_mvid:     db "m=video "
sdp_k_rtpmap96: db "a=rtpmap:96 VP8"
sdp_v_actpass:  db "actpass"
sdp_v_active:   db "active"
sdp_v_passive:  db "passive"

; Self-signed DER X.509v3 certificate template parts (204 bytes total)
; Layout:
;   [0..3]    30 81 C9 (Outer SEQUENCE, len 201)
;   [3..6]    30 81 94 (TBSCertificate SEQUENCE, len 148)
;   [6..11]   A0 03 02 01 02 (v3)
;   [11..13]  02 08 (INTEGER serial, 8 bytes -> patched at offset 13..20)
;   [21..28]  30 05 06 03 2B 65 70 (sigAlg: Ed25519 OID 1.3.101.112)
;   [28..58]  Issuer DN: CN=Assemblium-WebRTC (30 bytes)
;   [58..90]  Validity: 250101000000Z..350101000000Z (32 bytes)
;   [90..120] Subject DN: CN=Assemblium-WebRTC (30 bytes)
;   [120..122] 30 2A (SPKI SEQUENCE, len 42)
;   [122..129] 30 05 06 03 2B 65 6E (AlgId: X25519 OID 1.3.101.110)
;   [129..132] 03 21 00 (BIT STRING, 33 bytes -> 32B X25519 pubkey at 132..163)
;   [164..171] 30 05 06 03 2B 65 70 (SignatureAlgorithm)
;   [171..174] 03 21 00 (BIT STRING signature -> 32B SHA256(TBS) at 174..205)
; Total length = 206 bytes; TBS = bytes [3..164) = 161 bytes (0xA1); Outer = 203 bytes (0xCB)!
; Let's verify exact byte lengths:
;   TBS content:
;     v3:        5 bytes (A0 03 02 01 02)
;     serial:   10 bytes (02 08 + 8 bytes)
;     sigAlg:    7 bytes (30 05 06 03 2B 65 70)
;     issuer:   30 bytes (30 1C 31 1A 30 18 06 03 55 04 03 0C 11 "Assemblium-WebRTC")
;     validity: 32 bytes (30 1E 17 0D "250101000000Z" 17 0D "350101000000Z")
;     subject:  30 bytes (same as issuer)
;     SPKI:     44 bytes (30 2A 30 05 06 03 2B 65 6E 03 21 00 + 32B pubkey)
;   TBS content sum = 5 + 10 + 7 + 30 + 32 + 30 + 44 = 158 bytes (0x9E)
;   TBS TLV = 3 + 158 = 161 bytes (30 81 9E ...)
;   Outer sigAlg: 7 bytes (30 05 06 03 2B 65 70)
;   Outer sigVal: 35 bytes (03 21 00 + 32B sig)
;   Outer content sum = 161 + 7 + 35 = 203 bytes (0xCB)
;   Total DER length = 3 + 203 = 206 bytes!
rtc_cert_prefix:
    db 0x30, 0x81, 0xCB                 ; Outer SEQUENCE (203)
    db 0x30, 0x81, 0x9E                 ; TBSCertificate SEQUENCE (158)
    db 0xA0, 0x03, 0x02, 0x01, 0x02     ; [0] version = v3
    db 0x02, 0x08                       ; serialNumber INTEGER (8 bytes follow)
RTC_CERT_PRE_LEN equ $ - rtc_cert_prefix ; 13 bytes

rtc_cert_mid:
    db 0x30, 0x05, 0x06, 0x03, 0x2B, 0x65, 0x70
    ; Issuer: CN=Assemblium-WebRTC (30 bytes)
    db 0x30, 0x1C, 0x31, 0x1A, 0x30, 0x18, 0x06, 0x03, 0x55, 0x04, 0x03, 0x0C, 0x11
    db "Assemblium-WebRTC"
    ; Validity (32 bytes)
    db 0x30, 0x1E
    db 0x17, 0x0D, "250101000000Z"
    db 0x17, 0x0D, "350101000000Z"
    ; Subject: CN=Assemblium-WebRTC (30 bytes)
    db 0x30, 0x1C, 0x31, 0x1A, 0x30, 0x18, 0x06, 0x03, 0x55, 0x04, 0x03, 0x0C, 0x11
    db "Assemblium-WebRTC"
    ; SPKI header (12 bytes; 32-byte X25519 pubkey follows)
    db 0x30, 0x2A, 0x30, 0x05, 0x06, 0x03, 0x2B, 0x65, 0x6E, 0x03, 0x21, 0x00
RTC_CERT_MID_LEN equ $ - rtc_cert_mid   ; 111 bytes

rtc_cert_sig_hdr:
    db 0x30, 0x05, 0x06, 0x03, 0x2B, 0x65, 0x70
    db 0x03, 0x21, 0x00                 ; 32-byte signature follows
RTC_CERT_SIG_HDR_LEN equ $ - rtc_cert_sig_hdr ; 10 bytes

%define RTC_CERT_TOTAL_LEN  206         ; 13 + 8 + 111 + 32 + 10 + 32 = 206

; ============================================================================
; BSS Storage (Zero bytes on disk)
; ============================================================================
section .bss
align 16
g_rtc_peers:        resb (RTC_MAX_PEERS * RTC_PEER_SIZE)
align 16
g_rtc_vid:          resb (RTC_MAX_PEERS * RTC_VID_SIZE)
align 16
g_rtc_vid_asm:      resb (RTC_MAX_PEERS * RTC_VID_FRAME_MAX)
align 16
g_rtc_vid_rdy:      resb (RTC_MAX_PEERS * RTC_VID_FRAME_MAX)
align 16
g_rtc_vid_tx:       resb RTC_VID_FRAME_MAX
align 16
g_crc32c_table:     resd 256
g_crc32c_inited:    resb 1

; ============================================================================
; Text Section - Public Exports
; ============================================================================
section .text

global webrtc_create_peer
global webrtc_create_offer
global webrtc_create_answer
global webrtc_set_remote_desc
global webrtc_create_channel
global webrtc_connect_step
global webrtc_send
global webrtc_recv
global webrtc_get_state
global webrtc_close
global webrtc_enable_video
global webrtc_send_video_frame
global webrtc_recv_video_frame
global webrtc_get_srtp_stats

; ============================================================================
; SECTION 1: Core Utilities (Peer lookup, getsockname, CRC32c, Hex, Cert, RXQ)
; ============================================================================

; Internal: rtc_get_peer(edi=peer_id) -> rax = peer_ptr or 0 if invalid/inactive
rtc_get_peer:
    cmp edi, RTC_MAX_PEERS
    jae .bad
    mov eax, edi
    shl rax, RTC_PEER_SHIFT
    lea rcx, [rel g_rtc_peers]
    add rax, rcx
    cmp dword [rax + RTC_ACTIVE], 1
    jne .bad
    ret
.bad:
    xor eax, eax
    ret

; Internal: rtc_getsockname(rdi=fd, rsi=sa, rdx=len_ptr) -> rax
rtc_getsockname:
    mov eax, SYS_getsockname
    syscall
    ret

; Internal: rtc_sha256_snapshot(rdi=ctx112, rsi=out32)
rtc_sha256_snapshot:
    push rbx
    sub rsp, SHA256_CTX_SIZE    ; 8 + 8 + 112 = 128 (16B aligned)
    mov rbx, rsi
    mov rsi, rdi
    mov rdi, rsp
    mov edx, SHA256_CTX_SIZE
    call mem_copy
    mov rdi, rsp
    mov rsi, rbx
    call sha256_final
    add rsp, SHA256_CTX_SIZE
    pop rbx
    ret

; Internal: rtc_crc32c(rdi=data, rsi=len) -> eax = RFC 4960 CRC32c (Castagnoli)
rtc_crc32c:
    lea r8, [rel g_crc32c_table]
    cmp byte [rel g_crc32c_inited], 0
    jne .ready
    xor ecx, ecx
.init_t:
    mov eax, ecx
    mov edx, 8
.init_b:
    shr eax, 1
    jnc .no_xor
    xor eax, 0x82F63B78         ; Castagnoli reflected polynomial
.no_xor:
    dec edx
    jnz .init_b
    mov [r8 + rcx*4], eax
    inc ecx
    cmp ecx, 256
    jb .init_t
    mov byte [rel g_crc32c_inited], 1
.ready:
    mov eax, 0xFFFFFFFF
    test rsi, rsi
    jz .done
.lp:
    movzx ecx, byte [rdi]
    xor cl, al
    shr eax, 8
    xor eax, [r8 + rcx*4]
    inc rdi
    dec rsi
    jnz .lp
.done:
    not eax
    ret

; Internal: rtc_ct_memeq(rdi=a, rsi=b, rdx=len) -> eax = 1 equal, 0 diff
rtc_ct_memeq:
    xor eax, eax
    test rdx, rdx
    jz .check
.lp:
    mov cl, [rdi]
    xor cl, [rsi]
    or  al, cl
    inc rdi
    inc rsi
    dec rdx
    jnz .lp
.check:
    test al, al
    setz al
    movzx eax, al
    ret

; Internal: rtc_hex_encode_lower(rdi=dst, rsi=src, rdx=src_len) -> writes 2*src_len bytes + NUL
rtc_hex_encode_lower:
    lea r8, [rel rtc_hex_lo]
    xor ecx, ecx
.lp:
    cmp rcx, rdx
    jae .done
    movzx eax, byte [rsi + rcx]
    mov r9d, eax
    shr r9d, 4
    mov r9b, [r8 + r9]
    mov [rdi], r9b
    and eax, 0x0F
    mov al, [r8 + rax]
    mov [rdi + 1], al
    add rdi, 2
    inc rcx
    jmp .lp
.done:
    mov byte [rdi], 0
    ret

; Internal: rtc_hex_encode_fp(rdi=dst95, rsi=fp32) -> writes 95 bytes ("XX:XX:...:XX")
rtc_hex_encode_fp:
    lea r8, [rel rtc_hex_hi]
    xor ecx, ecx
.lp:
    movzx eax, byte [rsi + rcx]
    mov r9d, eax
    shr r9d, 4
    mov r9b, [r8 + r9]
    mov [rdi], r9b
    and eax, 0x0F
    mov al, [r8 + rax]
    mov [rdi + 1], al
    add rdi, 2
    inc ecx
    cmp ecx, 32
    jae .done
    mov byte [rdi], ':'
    inc rdi
    jmp .lp
.done:
    ret

; Internal: rtc_hex_nibble(dil=ch) -> eax = 0..15 or -1
rtc_hex_nibble:
    movzx eax, dil
    cmp al, '0'
    jb .bad
    cmp al, '9'
    jbe .dig
    cmp al, 'a'
    jb .chk_up
    cmp al, 'f'
    ja .bad
    sub eax, 'a' - 10
    ret
.chk_up:
    cmp al, 'A'
    jb .bad
    cmp al, 'F'
    ja .bad
    sub eax, 'A' - 10
    ret
.dig:
    sub eax, '0'
    ret
.bad:
    mov eax, -1
    ret

; Internal: rtc_parse_fp(rdi=str, rsi=len, rdx=out32) -> eax = 0 ok, -1 err
rtc_parse_fp:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; str
    mov r12, rsi                ; len
    mov r13, rdx                ; out32
    xor r14d, r14d              ; byte index 0..31
    xor rcx, rcx                ; str offset
.lp:
    cmp r14d, 32
    je .ok
    ; Skip ':' or spaces
.skip:
    cmp rcx, r12
    jae .fail
    movzx eax, byte [rbx + rcx]
    cmp al, ':'
    je .skip_inc
    cmp al, ' '
    je .skip_inc
    jmp .got_hi
.skip_inc:
    inc rcx
    jmp .skip
.got_hi:
    lea rax, [rcx + 1]
    cmp rax, r12
    jae .fail
    mov dil, [rbx + rcx]
    push rcx
    call rtc_hex_nibble
    pop rcx
    test eax, eax
    js .fail
    shl eax, 4
    push rax
    mov dil, [rbx + rcx + 1]
    push rcx
    call rtc_hex_nibble
    pop rcx
    pop r8
    test eax, eax
    js .fail
    or  eax, r8d
    mov [r13 + r14], al
    inc r14d
    add rcx, 2
    jmp .lp
.ok:
    xor eax, eax
    jmp .ret
.fail:
    mov eax, -1
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_parse_ipv4(rdi=str, rsi=len, rdx=out_net32) -> eax = 0 ok, -1 err
rtc_parse_ipv4:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    xor r8d, r8d                ; octet index 0..3
    xor r9d, r9d                ; result (little-endian = network byte order for 4 bytes)
    xor rcx, rcx                ; pos
.oct_lp:
    cmp rcx, r12
    jae .fail
    xor eax, eax                ; val
    xor edx, edx                ; digit_count
.dig_lp:
    cmp rcx, r12
    jae .dig_end
    movzx r10d, byte [rbx + rcx]
    sub r10d, '0'
    cmp r10d, 9
    ja .dig_end
    imul eax, 10
    add eax, r10d
    cmp eax, 255
    ja .fail
    inc edx
    inc rcx
    jmp .dig_lp
.dig_end:
    test edx, edx
    jz .fail
    ; Store octet at [r13 + r8]
    mov [r13 + r8], al
    inc r8d
    cmp r8d, 4
    je .done
    cmp rcx, r12
    jae .fail
    cmp byte [rbx + rcx], '.'
    jne .fail
    inc rcx
    jmp .oct_lp
.done:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov eax, -1
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_build_self_signed_cert(rdi=peer)
; Builds 206-byte DER X.509v3 certificate embedding random serial + X25519 pubkey,
; and computes SHA-256 fingerprint into RTC_LOCAL_FP.
rtc_build_self_signed_cert:
    push rbx
    push r12
    sub rsp, 24                 ; [0..7] serial8, 16B aligned (8+16+24=48)
    mov rbx, rdi                ; peer

    ; Generate 8-byte positive random serial number
    mov rdi, rsp
    mov esi, 8
    xor edx, edx
    call sys_getrandom
    and byte [rsp], 0x7F
    or  byte [rsp], 0x01

    lea r12, [rbx + RTC_LOCAL_CERT]
    ; 1. Prefix (13B)
    mov rdi, r12
    lea rsi, [rel rtc_cert_prefix]
    mov edx, RTC_CERT_PRE_LEN
    call mem_copy
    ; 2. Serial (8B) at +13
    lea rdi, [r12 + 13]
    mov rsi, rsp
    mov edx, 8
    call mem_copy
    ; 3. Mid (111B) at +21
    lea rdi, [r12 + 21]
    lea rsi, [rel rtc_cert_mid]
    mov edx, RTC_CERT_MID_LEN
    call mem_copy
    ; 4. Local X25519 pubkey (32B) at +132
    lea rdi, [r12 + 132]
    lea rsi, [rbx + RTC_LOCAL_PUB]
    mov edx, 32
    call mem_copy
    ; 5. Sig header (10B) at +164
    lea rdi, [r12 + 164]
    lea rsi, [rel rtc_cert_sig_hdr]
    mov edx, RTC_CERT_SIG_HDR_LEN
    call mem_copy
    ; 6. Signature = SHA-256(TBS bytes [3..164), len 161) at +174
    lea rdi, [r12 + 3]
    mov esi, 161
    lea rdx, [r12 + 174]
    call sha256_oneshot

    mov dword [rbx + RTC_LOCAL_CERT_LEN], RTC_CERT_TOTAL_LEN

    ; 7. Compute SHA-256 fingerprint of complete DER cert
    mov rdi, r12
    mov esi, RTC_CERT_TOTAL_LEN
    lea rdx, [rbx + RTC_LOCAL_FP]
    call sha256_oneshot

    add rsp, 24
    pop r12
    pop rbx
    ret

; Internal: rtc_rxq_push(rdi=peer, rsi=data, edx=len)
rtc_rxq_push:
    cmp dword [rdi + RTC_RXQ_CNT], RTC_RXQ_CAP
    jae .full
    cmp edx, RTC_RXQ_MSG_MAX
    jbe .len_ok
    mov edx, RTC_RXQ_MSG_MAX
.len_ok:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, edx
    mov eax, [rbx + RTC_RXQ_TAIL]
    mov [rbx + RTC_RXQ_LENS + rax*4], r12d
    shl rax, 11                 ; * 2048
    lea rdi, [rbx + RTC_RXQ_DATA + rax]
    mov edx, r12d
    call mem_copy
    mov eax, [rbx + RTC_RXQ_TAIL]
    inc eax
    and eax, (RTC_RXQ_CAP - 1)
    mov [rbx + RTC_RXQ_TAIL], eax
    inc dword [rbx + RTC_RXQ_CNT]
    pop r12
    pop rbx
.full:
    ret

; Internal: rtc_rxq_pop(rdi=peer, rsi=out_buf, edx=cap) -> rax = bytes copied (0 if empty)
rtc_rxq_pop:
    cmp dword [rdi + RTC_RXQ_CNT], 0
    je .empty
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx + RTC_RXQ_HEAD]
    mov r12d, [rbx + RTC_RXQ_LENS + rax*4]
    cmp r12d, edx
    jbe .cap_ok
    mov r12d, edx
.cap_ok:
    shl rax, 11
    lea rcx, [rbx + RTC_RXQ_DATA + rax]
    mov rdi, rsi
    mov rsi, rcx
    mov edx, r12d
    call mem_copy
    mov eax, [rbx + RTC_RXQ_HEAD]
    inc eax
    and eax, (RTC_RXQ_CAP - 1)
    mov [rbx + RTC_RXQ_HEAD], eax
    dec dword [rbx + RTC_RXQ_CNT]
    mov eax, r12d
    pop r12
    pop rbx
    ret
.empty:
    xor eax, eax
    ret

; ============================================================================
; SECTION 2: SDP Generation & Parsing (RFC 4566 / RFC 8841)
; ============================================================================

; Internal helper: append (rsi=src, rdx=len) to dst [r12 + r14] checking cap r13
rtc_buf_append:
    lea rax, [r14 + rdx]
    cmp rax, r13
    ja .trunc
    push rdx
    lea rdi, [r12 + r14]
    call mem_copy
    pop rdx
    add r14, rdx
    xor eax, eax
    ret
.trunc:
    mov eax, -1
    ret

; Internal: rtc_format_sdp(rdi=peer, rsi=sdp_out, edx=sdp_cap, ecx=is_offer) -> rax = sdp_len or -1
rtc_format_sdp:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 136                ; [0..31] num_buf, [32..127] fp_str (96B); 8+48+136=192 (16B aligned)

    mov rbx, rdi                ; peer
    mov r12, rsi                ; sdp_out
    mov r13d, edx               ; sdp_cap
    mov r15d, ecx               ; is_offer
    xor r14, r14                ; out_len

    test r13, r13
    jz .fail

    ; p1: "v=0\r\no=- "
    lea rsi, [rel sdp_p1]
    mov edx, SDP_P1_LEN
    call rtc_buf_append
    test eax, eax
    js .fail

    ; session id decimal
    mov rdi, [rbx + RTC_SESS_ID]
    mov rsi, rsp
    call u64_to_dec
    mov rsi, rsp
    mov rdx, rax
    call rtc_buf_append
    test eax, eax
    js .fail

    ; p2 (BUNDLE 0 1 if video enabled, else BUNDLE 0)
    cmp dword [rbx + RTC_VIDEO_EN], 0
    jne .use_p2_vid
    lea rsi, [rel sdp_p2]
    mov edx, SDP_P2_LEN
    jmp .app_p2
.use_p2_vid:
    lea rsi, [rel sdp_p2_vid]
    mov edx, SDP_P2_VID_LEN
.app_p2:
    call rtc_buf_append
    test eax, eax
    js .fail

    ; local UDP port decimal
    mov edi, [rbx + RTC_LOCAL_PORT]
    mov rsi, rsp
    call u64_to_dec
    mov rsi, rsp
    mov rdx, rax
    call rtc_buf_append
    test eax, eax
    js .fail

    ; p3
    lea rsi, [rel sdp_p3]
    mov edx, SDP_P3_LEN
    call rtc_buf_append
    test eax, eax
    js .fail

    ; local_ufrag (8 chars)
    lea rsi, [rbx + RTC_LOCAL_UFRAG]
    mov edx, 8
    call rtc_buf_append
    test eax, eax
    js .fail

    ; p4
    lea rsi, [rel sdp_p4]
    mov edx, SDP_P4_LEN
    call rtc_buf_append
    test eax, eax
    js .fail

    ; local_pwd (24 chars)
    lea rsi, [rbx + RTC_LOCAL_PWD]
    mov edx, 24
    call rtc_buf_append
    test eax, eax
    js .fail

    ; p5
    lea rsi, [rel sdp_p5]
    mov edx, SDP_P5_LEN
    call rtc_buf_append
    test eax, eax
    js .fail

    ; SHA-256 fingerprint (95 bytes: XX:XX:...:XX)
    lea rdi, [rsp + 32]
    lea rsi, [rbx + RTC_LOCAL_FP]
    call rtc_hex_encode_fp
    lea rsi, [rsp + 32]
    mov edx, 95
    call rtc_buf_append
    test eax, eax
    js .fail

    ; p6 (offer=actpass, answer=active)
    test r15d, r15d
    jz .use_ans
    lea rsi, [rel sdp_p6_off]
    mov edx, SDP_P6_OFF_LEN
    jmp .app_p6
.use_ans:
    lea rsi, [rel sdp_p6_ans]
    mov edx, SDP_P6_ANS_LEN
.app_p6:
    call rtc_buf_append
    test eax, eax
    js .fail

    ; candidate port decimal
    mov edi, [rbx + RTC_LOCAL_PORT]
    mov rsi, rsp
    call u64_to_dec
    mov rsi, rsp
    mov rdx, rax
    call rtc_buf_append
    test eax, eax
    js .fail

    ; p7: " typ host\r\n"
    lea rsi, [rel sdp_p7]
    mov edx, SDP_P7_LEN
    call rtc_buf_append
    test eax, eax
    js .fail

    ; Append m=video 9 UDP/TLS/RTP/SAVPF 96 + a=rtpmap:96 VP8/90000 when video is enabled
    cmp dword [rbx + RTC_VIDEO_EN], 0
    je .sdp_nul
    lea rsi, [rel sdp_p8_vid]
    mov edx, SDP_P8_VID_LEN
    call rtc_buf_append
    test eax, eax
    js .fail

.sdp_nul:
    ; NUL-terminate if room
    cmp r14, r13
    jae .ret_len
    mov byte [r12 + r14], 0
.ret_len:
    mov rax, r14
    jmp .done
.fail:
    mov rax, -1
.done:
    add rsp, 136
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; ============================================================================
; SECTION 3: STUN / ICE (RFC 5389 / RFC 8489)
; ============================================================================

; Internal: rtc_stun_append_mi_fp(rdi=pkt, esi=body_len_so_far, rdx=pwd, ecx=pwd_len) -> eax = total_pkt_len
; Appends MESSAGE-INTEGRITY-SHA256 (0x001C, 36B) and FINGERPRINT (0x8028, 8B).
rtc_stun_append_mi_fp:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8                  ; 8+32+8 = 48 (16B aligned)
    mov rbx, rdi                ; pkt
    mov r12d, esi               ; body_len (excluding 20B STUN hdr)
    mov r13, rdx                ; pwd
    mov r14d, ecx               ; pwd_len

    ; 1. MESSAGE-INTEGRITY-SHA256 (type=0x001C, len=32, total=36B)
    lea eax, [r12d + 36]
    rol ax, 8
    mov [rbx + 2], ax           ; header msg_len includes MI-SHA256

    lea eax, [r12d + 20]        ; length hashed = 20 + body_len
    mov rdi, r13                ; key = pwd
    mov esi, r14d               ; key_len
    mov rdx, rbx                ; data = pkt
    mov ecx, eax                ; data_len
    lea r8, [rbx + rax + 4]     ; out32 directly into attribute value
    push rax
    call hmac_sha256
    pop rax
    mov word [rbx + rax + 0], 0x1C00    ; be16(0x001C)
    mov word [rbx + rax + 2], 0x2000    ; be16(32)
    add r12d, 36

    ; 2. FINGERPRINT (type=0x8028, len=4, total=8B)
    lea eax, [r12d + 8]
    rol ax, 8
    mov [rbx + 2], ax           ; header msg_len includes FINGERPRINT

    lea esi, [r12d + 20]        ; total bytes before FINGERPRINT
    mov rdi, rbx
    push rsi
    call crc32_compute
    pop rsi
    xor eax, STUN_FP_XOR
    bswap eax
    mov word [rbx + rsi + 0], 0x2880    ; be16(0x8028)
    mov word [rbx + rsi + 2], 0x0400    ; be16(4)
    mov [rbx + rsi + 4], eax
    add r12d, 8

    lea eax, [r12d + 20]
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_send_stun_request(rdi=peer)
rtc_send_stun_request:
    push rbx
    push r12
    push r13
    mov rbx, rdi                ; peer
    lea r12, [rbx + RTC_TX_BUF]

    ; STUN Header (20B)
    mov word [r12 + 0], 0x0100          ; be16(0x0001) Binding Request
    mov word [r12 + 2], 0               ; length filled later
    mov eax, STUN_MAGIC_COOKIE
    bswap eax
    mov [r12 + 4], eax
    lea rdi, [r12 + 8]
    lea rsi, [rbx + RTC_STUN_TXID]
    mov edx, 12
    call mem_copy

    mov r13d, 20                ; write offset

    ; Attribute 1: USERNAME (0x0006) = "<remote_ufrag>:<local_ufrag>"
    mov word [r12 + r13 + 0], 0x0600    ; be16(0x0006)
    mov eax, [rbx + RTC_REMOTE_UFRAG_LEN]
    add eax, 1 + 8              ; remote_ufrag + ':' + 8-byte local_ufrag
    mov ecx, eax
    rol cx, 8
    mov [r12 + r13 + 2], cx
    add r13d, 4
    ; Copy remote_ufrag
    push rax
    lea rdi, [r12 + r13]
    lea rsi, [rbx + RTC_REMOTE_UFRAG]
    mov edx, [rbx + RTC_REMOTE_UFRAG_LEN]
    call mem_copy
    mov eax, [rbx + RTC_REMOTE_UFRAG_LEN]
    add r13d, eax
    mov byte [r12 + r13], ':'
    inc r13d
    lea rdi, [r12 + r13]
    lea rsi, [rbx + RTC_LOCAL_UFRAG]
    mov edx, 8
    call mem_copy
    add r13d, 8
    pop rax
    ; Pad to 4-byte boundary
    mov ecx, eax
    neg ecx
    and ecx, 3
.pad_u:
    test ecx, ecx
    jz .pad_u_done
    mov byte [r12 + r13], 0
    inc r13d
    dec ecx
    jmp .pad_u
.pad_u_done:

    ; Attribute 2: PRIORITY (0x0024, len=4, val=0x6E7F1EFF)
    mov word [r12 + r13 + 0], 0x2400    ; be16(0x0024)
    mov word [r12 + r13 + 2], 0x0400    ; be16(4)
    mov dword [r12 + r13 + 4], 0xFF1E7F6E ; be32(0x6E7F1EFF)
    add r13d, 8

    ; Append MESSAGE-INTEGRITY-SHA256 (key = remote_pwd) + FINGERPRINT
    mov rdi, r12
    lea esi, [r13d - 20]
    lea rdx, [rbx + RTC_REMOTE_PWD]
    mov ecx, [rbx + RTC_REMOTE_PWD_LEN]
    call rtc_stun_append_mi_fp
    mov r13d, eax

    ; Send UDP datagram to RTC_REMOTE_SA
    mov edi, [rbx + RTC_FD]
    mov rsi, r12
    mov edx, r13d
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto

    cmp dword [rbx + RTC_ICE_STAGE], 0
    jne .done
    mov dword [rbx + RTC_ICE_STAGE], 1
.done:
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_handle_stun(rdi=peer, rsi=pkt, edx=pkt_len, rcx=src_sa)
rtc_handle_stun:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [0..31] expected_mi32, [32] src_sa (8+48+40=96, 16B aligned)

    mov rbx, rdi                ; peer
    mov r12, rsi                ; pkt
    mov r13d, edx               ; pkt_len
    mov [rsp + 32], rcx         ; src_sa

    cmp r13d, 20
    jb .done
    ; Verify magic cookie 0x2112A442
    mov eax, [r12 + 4]
    bswap eax
    cmp eax, STUN_MAGIC_COOKIE
    jne .done

    ; Verify header length <= pkt_len - 20
    movzx r14d, word [r12 + 2]
    rol r14w, 8
    lea eax, [r14d + 20]
    cmp eax, r13d
    ja .done
    mov r13d, eax               ; exact STUN message length

    ; Verify FINGERPRINT attribute if present at tail (last 8 bytes: 0x8028 0x0004 <fp>)
    cmp r13d, 28
    jb .fp_ok
    cmp word [r12 + r13 - 8], 0x2880
    jne .fp_ok
    cmp word [r12 + r13 - 6], 0x0400
    jne .fp_ok
    mov rdi, r12
    lea esi, [r13d - 8]
    call crc32_compute
    xor eax, STUN_FP_XOR
    bswap eax
    cmp eax, [r12 + r13 - 4]
    jne .done                   ; bad STUN FINGERPRINT -> drop!
.fp_ok:

    ; Check STUN message type
    movzx r15d, word [r12 + 0]
    rol r15w, 8
    cmp r15d, STUN_BIND_REQ
    je .on_req
    cmp r15d, STUN_BIND_RESP
    je .on_resp
    jmp .done

.on_req:
    ; Optional MI-SHA256 check using local_pwd (if located right before FINGERPRINT)
    cmp r13d, 20 + 36 + 8
    jb .req_send_resp
    cmp word [r12 + r13 - 44], 0x1C00
    jne .req_send_resp
    cmp word [r12 + r13 - 42], 0x2000
    jne .req_send_resp
    ; Temporarily set msg_len to exclude FINGERPRINT (len - 8)
    movzx eax, word [r12 + 2]
    push rax
    lea ecx, [r14d - 8]
    rol cx, 8
    mov [r12 + 2], cx
    lea rdi, [rbx + RTC_LOCAL_PWD]
    mov esi, 24
    mov rdx, r12
    lea ecx, [r13d - 44]
    mov r8, rsp
    add r8, 8                   ; [rsp_orig + 0]
    call hmac_sha256
    pop rax
    mov [r12 + 2], ax
    mov rdi, rsp
    lea rsi, [r12 + r13 - 40]
    mov edx, 32
    call rtc_ct_memeq
    test eax, eax
    jz .done                    ; bad MI-SHA256 -> drop!

.req_send_resp:
    mov dword [rbx + RTC_ICE_GOT_REQ], 1
    ; Build STUN Binding Success Response (0x0101) in RTC_TX_BUF
    lea rbp, [rbx + RTC_TX_BUF]
    mov word [rbp + 0], 0x0101          ; be16(0x0101)
    mov word [rbp + 2], 0
    mov eax, STUN_MAGIC_COOKIE
    bswap eax
    mov [rbp + 4], eax
    ; Echo 12-byte Transaction ID from request
    lea rdi, [rbp + 8]
    lea rsi, [r12 + 8]
    mov edx, 12
    call mem_copy

    ; Attribute 1: XOR-MAPPED-ADDRESS (0x0020, len=8)
    mov word [rbp + 20], 0x2000         ; be16(0x0020)
    mov word [rbp + 22], 0x0800         ; be16(8)
    mov byte [rbp + 24], 0x00
    mov byte [rbp + 25], 0x01           ; IPv4
    mov rcx, [rsp + 32]                 ; src_sa
    movzx eax, word [rcx + 2]           ; sin_port (BE)
    xor eax, 0x1221                     ; XOR be16(0x2112)
    mov [rbp + 26], ax
    mov eax, [rcx + 4]                  ; sin_addr (BE)
    mov edx, STUN_MAGIC_COOKIE
    bswap edx
    xor eax, edx
    mov [rbp + 28], eax

    ; Append MESSAGE-INTEGRITY-SHA256 (key = local_pwd) + FINGERPRINT
    mov rdi, rbp
    mov esi, 12                         ; XOR-MAPPED-ADDRESS TLV size
    lea rdx, [rbx + RTC_LOCAL_PWD]
    mov ecx, 24
    call rtc_stun_append_mi_fp
    mov edx, eax

    mov edi, [rbx + RTC_FD]
    mov rsi, rbp
    xor ecx, ecx
    mov r8, [rsp + 32]
    mov r9d, 16
    call sys_sendto
    jmp .done

.on_resp:
    ; Verify 12-byte Transaction ID matches our outgoing STUN request
    lea rdi, [r12 + 8]
    lea rsi, [rbx + RTC_STUN_TXID]
    mov edx, 12
    call rtc_ct_memeq
    test eax, eax
    jz .done

    ; Verify MI-SHA256 using remote_pwd if present
    cmp r13d, 20 + 36 + 8
    jb .resp_ok
    cmp word [r12 + r13 - 44], 0x1C00
    jne .resp_ok
    cmp word [r12 + r13 - 42], 0x2000
    jne .resp_ok
    movzx eax, word [r12 + 2]
    push rax
    lea ecx, [r14d - 8]
    rol cx, 8
    mov [r12 + 2], cx
    lea rdi, [rbx + RTC_REMOTE_PWD]
    mov esi, [rbx + RTC_REMOTE_PWD_LEN]
    mov rdx, r12
    lea ecx, [r13d - 44]
    mov r8, rsp
    add r8, 8
    call hmac_sha256
    pop rax
    mov [r12 + 2], ax
    mov rdi, rsp
    lea rsi, [r12 + r13 - 40]
    mov edx, 32
    call rtc_ct_memeq
    test eax, eax
    jz .done

.resp_ok:
    mov dword [rbx + RTC_ICE_GOT_RESP], 1
    mov dword [rbx + RTC_ICE_STAGE], 2
    mov qword [rbx + RTC_LAST_TX_US], 0 ; trigger immediate DTLS start!

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; ============================================================================
; SECTION 4: DTLS 1.3 Key Schedule, Record Protection & Handshake
; ============================================================================

; Internal: rtc_dtls_build_nonce(rdi=out12, rsi=iv12, edx=epoch, rcx=seq48)
rtc_dtls_build_nonce:
    mov rax, [rsi]
    mov [rdi], rax
    mov eax, [rsi + 8]
    mov [rdi + 8], eax
    ; XOR be16(epoch) at bytes 4..5
    mov eax, edx
    rol ax, 8
    xor [rdi + 4], ax
    ; XOR be48(seq48) at bytes 6..11
    mov rax, rcx
    bswap rax                   ; top 6 bytes of rax are be48(seq) in bytes 2..7
    shr rax, 16                 ; low 6 bytes of rax are be48(seq)
    xor [rdi + 6], eax
    shr rax, 32
    xor [rdi + 10], ax
    ret

; Internal: rtc_dtls_derive_hs_keys(rdi=peer, rsi=th_ch_sh32)
rtc_dtls_derive_hs_keys:
    push rbx
    push r12
    sub rsp, 88                 ; [0..31] early, [32..63] derived, [64..79] align (8+16+88=112)
    mov rbx, rdi
    mov r12, rsi                ; th_ch_sh32

    ; early_secret = HKDF-Extract(0, zero32)
    xor edi, edi
    xor esi, esi
    lea rdx, [rel rtc_zero32]
    mov ecx, 32
    mov r8, rsp
    call hkdf_extract

    ; derived = HKDF-Expand-Label(early, "derived", SHA256(""), 32)
    mov rdi, rsp
    lea rsi, [rel rtc_lbl_derived]
    mov edx, 7
    lea rcx, [rel rtc_sha256_empty]
    mov r8d, 32
    lea r9, [rsp + 32]
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    ; hs_secret = HKDF-Extract(derived, shared_secret)
    lea rdi, [rsp + 32]
    mov esi, 32
    lea rdx, [rbx + RTC_SHARED_SECRET]
    mov ecx, 32
    lea r8, [rbx + RTC_HS_SECRET]
    call hkdf_extract

    ; c_hs_secret = HKDF-Expand-Label(hs_secret, "c hs traffic", th, 32)
    lea rdi, [rbx + RTC_HS_SECRET]
    lea rsi, [rel rtc_lbl_c_hs]
    mov edx, 12
    mov rcx, r12
    mov r8d, 32
    lea r9, [rbx + RTC_C_HS_SECRET]
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    ; s_hs_secret = HKDF-Expand-Label(hs_secret, "s hs traffic", th, 32)
    lea rdi, [rbx + RTC_HS_SECRET]
    lea rsi, [rel rtc_lbl_s_hs]
    mov edx, 12
    mov rcx, r12
    mov r8d, 32
    lea r9, [rbx + RTC_S_HS_SECRET]
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    ; c_hs_key (16) & c_hs_iv (12)
    lea rdi, [rbx + RTC_C_HS_SECRET]
    lea rsi, [rel rtc_lbl_key]
    mov edx, 3
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_C_HS_KEY]
    sub rsp, 16
    mov qword [rsp], 16
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rbx + RTC_C_HS_SECRET]
    lea rsi, [rel rtc_lbl_iv]
    mov edx, 2
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_C_HS_IV]
    sub rsp, 16
    mov qword [rsp], 12
    call hkdf_expand_label
    add rsp, 16

    ; s_hs_key (16) & s_hs_iv (12)
    lea rdi, [rbx + RTC_S_HS_SECRET]
    lea rsi, [rel rtc_lbl_key]
    mov edx, 3
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_S_HS_KEY]
    sub rsp, 16
    mov qword [rsp], 16
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rbx + RTC_S_HS_SECRET]
    lea rsi, [rel rtc_lbl_iv]
    mov edx, 2
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_S_HS_IV]
    sub rsp, 16
    mov qword [rsp], 12
    call hkdf_expand_label
    add rsp, 16

    add rsp, 88
    pop r12
    pop rbx
    ret

; Internal: rtc_dtls_derive_app_keys(rdi=peer, rsi=th_sfin32)
rtc_dtls_derive_app_keys:
    push rbx
    push r12
    sub rsp, 40                 ; [0..31] derived2, 8+16+40=64 (16B aligned)
    mov rbx, rdi
    mov r12, rsi

    ; derived2 = HKDF-Expand-Label(hs_secret, "derived", SHA256(""), 32)
    lea rdi, [rbx + RTC_HS_SECRET]
    lea rsi, [rel rtc_lbl_derived]
    mov edx, 7
    lea rcx, [rel rtc_sha256_empty]
    mov r8d, 32
    mov r9, rsp
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    ; master_secret = HKDF-Extract(derived2, zero32)
    mov rdi, rsp
    mov esi, 32
    lea rdx, [rel rtc_zero32]
    mov ecx, 32
    lea r8, [rbx + RTC_MASTER_SECRET]
    call hkdf_extract

    ; c_ap_secret & s_ap_secret
    lea rdi, [rbx + RTC_MASTER_SECRET]
    lea rsi, [rel rtc_lbl_c_ap]
    mov edx, 12
    mov rcx, r12
    mov r8d, 32
    lea r9, [rbx + RTC_C_AP_SECRET]
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rbx + RTC_MASTER_SECRET]
    lea rsi, [rel rtc_lbl_s_ap]
    mov edx, 12
    mov rcx, r12
    mov r8d, 32
    lea r9, [rbx + RTC_S_AP_SECRET]
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    ; c_ap_key/iv & s_ap_key/iv
    lea rdi, [rbx + RTC_C_AP_SECRET]
    lea rsi, [rel rtc_lbl_key]
    mov edx, 3
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_C_AP_KEY]
    sub rsp, 16
    mov qword [rsp], 16
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rbx + RTC_C_AP_SECRET]
    lea rsi, [rel rtc_lbl_iv]
    mov edx, 2
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_C_AP_IV]
    sub rsp, 16
    mov qword [rsp], 12
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rbx + RTC_S_AP_SECRET]
    lea rsi, [rel rtc_lbl_key]
    mov edx, 3
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_S_AP_KEY]
    sub rsp, 16
    mov qword [rsp], 16
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rbx + RTC_S_AP_SECRET]
    lea rsi, [rel rtc_lbl_iv]
    mov edx, 2
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rbx + RTC_S_AP_IV]
    sub rsp, 16
    mov qword [rsp], 12
    call hkdf_expand_label
    add rsp, 16

    ; Derive DTLS-SRTP session keys via RFC 5705 / RFC 8446 exporter ("EXTRACTOR-dtls_srtp")
    mov rdi, rbx
    mov rsi, r12
    call rtc_dtls_derive_srtp_keys

    add rsp, 40
    pop r12
    pop rbx
    ret

; Internal: rtc_dtls_wrap_record(rdi=out, sil=ct, edx=epoch, rcx=seq48, r8=pt, r9d=pt_len,
;                                [rsp+8]=key16, [rsp+16]=iv12) -> rax = total_rec_len
rtc_dtls_wrap_record:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [0..11] nonce12; 8+48+24=80 (16B aligned)

    mov rbx, rdi                ; out
    mov r12d, edx               ; epoch
    mov r13, rcx                ; seq48
    mov r14, r8                 ; pt
    mov r15d, r9d               ; pt_len

    ; Write 13-byte DTLS record header
    mov [rbx + 0], sil          ; content_type
    mov byte [rbx + 1], 0xFE    ; DTLS 1.2/1.3 legacy version
    mov byte [rbx + 2], 0xFD
    mov eax, r12d
    rol ax, 8
    mov [rbx + 3], ax           ; epoch BE
    ; Write 48-bit sequence number BE at bytes 5..10
    mov rax, r13
    bswap rax
    shr rax, 16
    mov [rbx + 5], eax
    shr rax, 32
    mov [rbx + 9], ax

    test r12d, r12d
    jnz .enc_rec

    ; Epoch 0: plaintext
    mov eax, r15d
    rol ax, 8
    mov [rbx + 11], ax
    lea rdi, [rbx + 13]
    mov rsi, r14
    mov edx, r15d
    call mem_copy
    lea eax, [r15d + 13]
    jmp .done

.enc_rec:
    ; Epoch > 0: AES-128-GCM with 13B header as AAD
    lea eax, [r15d + 16]
    rol ax, 8
    mov [rbx + 11], ax

    mov rdi, rsp                ; nonce12
    mov rsi, [rbp + 24]         ; iv12
    mov edx, r12d               ; epoch
    mov rcx, r13                ; seq48
    call rtc_dtls_build_nonce

    mov rdi, [rbp + 16]         ; key16
    mov rsi, rsp                ; nonce12
    mov rdx, rbx                ; aad = 13B header
    mov ecx, 13
    mov r8, r14                 ; pt
    mov r9d, r15d               ; pt_len
    lea rax, [rbx + 13]         ; ct_out
    lea r10, [rbx + 13 + r15]   ; tag16_out
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call aes128_gcm_encrypt
    add rsp, 16

    lea eax, [r15d + 29]        ; 13 + pt_len + 16
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: rtc_dtls_unwrap_record(rdi=rec, esi=rec_len, rdx=key16, rcx=iv12, r8=pt_out) -> rax = pt_len or -1
rtc_dtls_unwrap_record:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [0..11] nonce12, [16] saved pt_len (5 pushes+ret=48, +32=80, 16B aligned)

    mov rbx, rdi                ; rec
    mov r12d, esi               ; rec_len
    mov r13, rdx                ; key16
    mov r14, rcx                ; iv12
    mov r15, r8                 ; pt_out

    cmp r12d, 13
    jb .fail
    movzx eax, word [rbx + 11]
    rol ax, 8                   ; frag_len
    lea ecx, [eax + 13]
    cmp ecx, r12d
    ja .fail

    movzx edx, word [rbx + 3]
    rol dx, 8                   ; epoch
    test edx, edx
    jnz .dec_rec

    ; Epoch 0: plaintext copy
    mov [rsp + 16], rax
    mov rdi, r15
    lea rsi, [rbx + 13]
    mov edx, eax
    call mem_copy
    mov rax, [rsp + 16]
    jmp .done

.dec_rec:
    cmp eax, 16
    jb .fail
    sub eax, 16                 ; pt_len
    mov [rsp + 16], rax         ; save pt_len

    ; Extract 48-bit sequence number BE from bytes 5..10
    mov ecx, [rbx + 5]
    bswap ecx
    movzx r8d, word [rbx + 9]
    rol r8w, 8
    shl rcx, 16
    or  rcx, r8                 ; rcx = seq48

    ; Build nonce12 at [rsp]
    mov rdi, rsp
    mov rsi, r14
    ; edx already has epoch
    call rtc_dtls_build_nonce

    mov rax, [rsp + 16]         ; pt_len
    mov rdi, r13                ; key16
    mov rsi, rsp                ; nonce12
    mov rdx, rbx                ; aad = 13B header
    mov ecx, 13
    lea r8, [rbx + 13]          ; ct
    mov r9d, eax                ; ct_len = pt_len
    lea r10, [rbx + 13 + rax]   ; tag16_in
    sub rsp, 16
    mov [rsp + 0], r15          ; pt_out
    mov [rsp + 8], r10          ; tag16_in
    call aes128_gcm_decrypt
    add rsp, 16
    test rax, rax
    js .fail
    mov rax, [rsp + 16]
    jmp .done

.fail:
    mov rax, -1
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_dtls_send_alert(rdi=peer, sil=level, dl=desc)
rtc_dtls_send_alert:
    push rbx
    sub rsp, 32                 ; 15-byte alert record (1 push+ret=16, +32=48, 16B aligned)
    mov rbx, rdi
    mov byte [rsp + 0], DTLS_CT_ALERT
    mov byte [rsp + 1], 0xFE
    mov byte [rsp + 2], 0xFD
    mov word [rsp + 3], 0       ; epoch 0
    mov dword [rsp + 5], 0
    mov word [rsp + 9], 0
    mov word [rsp + 11], 0x0200 ; be16(2)
    mov [rsp + 13], sil         ; level (2=fatal)
    mov [rsp + 14], dl          ; desc (42=bad_certificate)
    mov edi, [rbx + RTC_FD]
    mov rsi, rsp
    mov edx, 15
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    add rsp, 32
    pop rbx
    ret

; Internal: rtc_write_hs_hdr(rdi=buf, sil=msg_type, edx=body_len, cx=msg_seq)
rtc_write_hs_hdr:
    mov [rdi + 0], sil
    mov eax, edx
    bswap eax
    shr eax, 8                  ; 24-bit BE in low 3 bytes
    mov [rdi + 1], al
    mov [rdi + 2], ah
    shr eax, 16
    mov [rdi + 3], al
    rol cx, 8
    mov [rdi + 4], cx
    mov byte [rdi + 6], 0       ; frag_off = 0
    mov byte [rdi + 7], 0
    mov byte [rdi + 8], 0
    mov eax, edx
    bswap eax
    shr eax, 8
    mov [rdi + 9], al
    mov [rdi + 10], ah
    shr eax, 16
    mov [rdi + 11], al
    ret

; Internal: rtc_dtls_build_cert_msg(rdi=peer, rsi=dst, edx=msg_seq) -> eax = total hs msg len
rtc_dtls_build_cert_msg:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13d, edx

    ; Body layout: req_ctx_len(1)=0, list_len(3)=cert_len+5, cert_len(3), cert_der, ext_len(2)=0
    mov eax, [rbx + RTC_LOCAL_CERT_LEN]
    lea edx, [eax + 9]          ; total body len = 1 + 3 + 3 + cert_len + 2
    mov rdi, r12
    mov sil, DTLS_HT_CERTIFICATE
    mov ecx, r13d
    call rtc_write_hs_hdr

    mov eax, [rbx + RTC_LOCAL_CERT_LEN]
    mov byte [r12 + 12], 0      ; cert_request_context_len = 0
    lea ecx, [eax + 5]          ; cert_list_len = 3 + cert_len + 2
    mov edx, ecx
    bswap edx
    shr edx, 8
    mov [r12 + 13], dl
    shr edx, 8
    mov [r12 + 14], dl
    shr edx, 8
    mov [r12 + 15], dl
    mov edx, eax                ; cert_len
    bswap edx
    shr edx, 8
    mov [r12 + 16], dl
    shr edx, 8
    mov [r12 + 17], dl
    shr edx, 8
    mov [r12 + 18], dl

    lea rdi, [r12 + 19]
    lea rsi, [rbx + RTC_LOCAL_CERT]
    mov edx, eax
    push rax
    call mem_copy
    pop rax
    mov word [r12 + 19 + rax], 0 ; cert extensions_len = 0
    add eax, 21                 ; 12 + 9 + cert_len
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_dtls_verify_peer_cert(rdi=peer, rsi=hs_msg, edx=hs_len) -> eax = 0 ok, -1 mismatch
; Parses DTLS Certificate message, computes SHA-256(peer_cert_der), compares strictly vs RTC_REMOTE_FP.
rtc_dtls_verify_peer_cert:
    push rbx
    push r12
    sub rsp, 40                 ; [0..31] actual_fp; 8+16+40=64 (16B aligned)
    mov rbx, rdi
    mov r12, rsi

    cmp edx, 21
    jb .bad
    cmp byte [r12 + 0], DTLS_HT_CERTIFICATE
    jne .bad

    ; Extract 24-bit BE cert_len at offset 16..18
    movzx eax, byte [r12 + 16]
    shl eax, 16
    movzx ecx, byte [r12 + 17]
    shl ecx, 8
    or  eax, ecx
    movzx ecx, byte [r12 + 18]
    or  eax, ecx                ; eax = peer_cert_len

    test eax, eax
    jz .bad
    lea ecx, [eax + 19]
    cmp ecx, edx
    ja .bad

    ; Compute actual_fp[32] = SHA-256(peer_cert_der, peer_cert_len)
    lea rdi, [r12 + 19]
    mov esi, eax
    mov rdx, rsp
    call sha256_oneshot

    ; Constant-time comparison against remote SDP SHA-256 fingerprint!
    mov rdi, rsp
    lea rsi, [rbx + RTC_REMOTE_FP]
    mov edx, 32
    call rtc_ct_memeq
    test eax, eax
    jz .mismatch

    mov dword [rbx + RTC_FP_VERIFIED], 1
    xor eax, eax
    jmp .done

.mismatch:
    mov rdi, rbx
    mov sil, 2                  ; fatal alert
    mov dl, 42                  ; bad_certificate
    call rtc_dtls_send_alert
.bad:
    mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    mov dword [rbx + RTC_ERR_CODE], -1
    mov eax, -1
.done:
    add rsp, 40
    pop r12
    pop rbx
    ret

; Internal: rtc_dtls_send_flight1(rdi=peer) - Client sends ClientHello
rtc_dtls_send_flight1:
    push rbx
    push r12
    sub rsp, 136                ; [0..119] ClientHello hs msg (2 pushes+ret=24, +136=160, 16B aligned)
    mov rbx, rdi

    ; Generate 32-byte client_random
    lea rdi, [rbx + RTC_CLIENT_RAND]
    mov esi, 32
    xor edx, edx
    call sys_getrandom

    ; Build ClientHello body (97 bytes) at [rsp+12]:
    ;   [0..1]   0xFE, 0xFD (legacy_version)
    ;   [2..33]  client_random[32]
    ;   [34]     0 (session_id_len)
    ;   [35]     0 (cookie_len)
    ;   [36..41] 0x00, 0x04, 0x13, 0x01, 0x13, 0x03 (cipher suites)
    ;   [42..43] 0x01, 0x00 (compression)
    ;   [44..45] 0x00, 0x33 (extensions_len = 51)
    ;   [46..52] 0x00, 0x2B, 0x00, 0x03, 0x02, 0xFE, 0xFC (supported_versions: DTLS 1.3)
    ;   [53..96] 0x00, 0x33, 0x00, 0x28, 0x00, 0x26, 0x00, 0x1D, 0x00, 0x20 + local_pub[32] (key_share 44B)
    ;   Total body = 97 bytes; Total HS msg = 12 + 97 = 109 bytes
    mov rdi, rsp
    mov sil, DTLS_HT_CLIENT_HELLO
    mov edx, 97
    xor ecx, ecx                ; msg_seq = 0
    call rtc_write_hs_hdr

    mov byte [rsp + 12], 0xFE
    mov byte [rsp + 13], 0xFD
    lea rdi, [rsp + 14]
    lea rsi, [rbx + RTC_CLIENT_RAND]
    mov edx, 32
    call mem_copy
    mov byte [rsp + 46], 0      ; session_id_len
    mov byte [rsp + 47], 0      ; cookie_len
    mov word [rsp + 48], 0x0400 ; cipher_suites len = 4
    mov word [rsp + 50], 0x0113 ; TLS_AES_128_GCM_SHA256
    mov word [rsp + 52], 0x0313 ; TLS_CHACHA20_POLY1305_SHA256
    mov byte [rsp + 54], 1      ; comp len
    mov byte [rsp + 55], 0      ; null comp
    mov word [rsp + 56], 0x3300 ; ext_len = 51
    ; supported_versions (7B)
    mov word [rsp + 58], 0x2B00
    mov word [rsp + 60], 0x0300
    mov byte [rsp + 62], 2
    mov byte [rsp + 63], 0xFE
    mov byte [rsp + 64], 0xFC
    ; key_share (44B)
    mov word [rsp + 65], 0x3300 ; ext type 0x0033
    mov word [rsp + 67], 0x2800 ; ext len = 40
    mov word [rsp + 69], 0x2600 ; client_shares len = 38
    mov word [rsp + 71], 0x1D00 ; group x25519 (0x001D)
    mov word [rsp + 73], 0x2000 ; key_exchange len = 32
    lea rdi, [rsp + 75]
    lea rsi, [rbx + RTC_LOCAL_PUB]
    mov edx, 32
    call mem_copy

    ; Initialize SHA-256 transcript and hash ClientHello (109 bytes)
    lea rdi, [rbx + RTC_TRANSCRIPT]
    call sha256_init
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, 109
    call sha256_update

    ; Wrap into epoch=0 DTLS record inside RTC_FLIGHT_BUF
    lea rdi, [rbx + RTC_FLIGHT_BUF]
    mov sil, DTLS_CT_HANDSHAKE
    xor edx, edx                ; epoch 0
    mov rcx, [rbx + RTC_TX_SEQ_E0]
    inc qword [rbx + RTC_TX_SEQ_E0]
    mov r8, rsp
    mov r9d, 109
    sub rsp, 16
    mov qword [rsp], 0
    mov qword [rsp + 8], 0
    call rtc_dtls_wrap_record
    add rsp, 16
    mov [rbx + RTC_FLIGHT_LEN], eax

    ; Send Flight 1 UDP datagram
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, eax
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto

    mov dword [rbx + RTC_DTLS_STAGE], 1
    call sys_now_us
    mov [rbx + RTC_LAST_TX_US], rax

    add rsp, 136
    pop r12
    pop rbx
    ret

; Internal: rtc_dtls_handle_flight1(rdi=peer, rsi=ch_msg, edx=ch_len) -> eax = 0 ok, -1 err
; Server receives ClientHello, builds & sends Flight 2 (SH + encrypted SCert + encrypted SFin).
rtc_dtls_handle_flight1:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 424                ; [0..319] scratch hs msg, [320..351] th/hash, [352..383] fin_key, [384..415] verify_data
    ; Align check: 6 pushes = 48 + 8 = 56; + 424 = 480 (16B aligned!)

    mov rbx, rdi
    mov r12, rsi                ; ch_msg
    mov r13d, edx               ; ch_len

    cmp r13d, 107
    jb .fail
    cmp byte [r12 + 0], DTLS_HT_CLIENT_HELLO
    jne .fail
    ; Verify x25519 key_share at offset 71 (0x001D, len 0x0020)
    cmp word [r12 + 71], 0x1D00
    jne .fail
    cmp word [r12 + 73], 0x2000
    jne .fail

    ; Copy peer_pub[32] & compute X25519 shared secret
    lea rdi, [rbx + RTC_PEER_PUB]
    lea rsi, [r12 + 75]
    mov edx, 32
    call mem_copy

    lea rdi, [rbx + RTC_SHARED_SECRET]
    lea rsi, [rbx + RTC_LOCAL_PRIV]
    lea rdx, [rbx + RTC_PEER_PUB]
    call x25519_scalarmult

    ; Reject all-zero shared secret
    lea rdi, [rbx + RTC_SHARED_SECRET]
    lea rsi, [rel rtc_zero32]
    mov edx, 32
    call rtc_ct_memeq
    test eax, eax
    jnz .fail

    ; Init transcript & hash ClientHello
    lea rdi, [rbx + RTC_TRANSCRIPT]
    call sha256_init
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, r12
    mov edx, r13d
    call sha256_update

    ; Generate 32-byte server_random
    lea rdi, [rbx + RTC_SERVER_RAND]
    mov esi, 32
    xor edx, edx
    call sys_getrandom

    ; Build ServerHello (body=89B, total=101B) in [rsp+0..100]:
    ;   [12..13] 0xFE, 0xFD
    ;   [14..45] server_random[32]
    ;   [46]     0 (session_id_len)
    ;   [47..48] 0x13, 0x01 (TLS_AES_128_GCM_SHA256)
    ;   [49]     0 (comp)
    ;   [50..51] 0x00, 0x2F (ext_len = 47)
    ;   [52..57] 0x00, 0x2B, 0x00, 0x02, 0xFE, 0xFC (supported_versions 6B)
    ;   [58..99] 0x00, 0x33, 0x00, 0x24, 0x00, 0x1D, 0x00, 0x20 + local_pub[32] (key_share 40B -> wait: 6+40=46=0x2E, total=98)
    ; Let's verify: 12+2+32+1+2+1+2 + 6 + 40 = 98 bytes! Body = 86 bytes!
    mov rdi, rsp
    mov sil, DTLS_HT_SERVER_HELLO
    mov edx, 86
    xor ecx, ecx                ; msg_seq = 0
    call rtc_write_hs_hdr

    mov byte [rsp + 12], 0xFE
    mov byte [rsp + 13], 0xFD
    lea rdi, [rsp + 14]
    lea rsi, [rbx + RTC_SERVER_RAND]
    mov edx, 32
    call mem_copy
    mov byte [rsp + 46], 0      ; session_id_len
    mov word [rsp + 47], 0x0113 ; TLS_AES_128_GCM_SHA256
    mov byte [rsp + 49], 0      ; comp
    mov word [rsp + 50], 0x2E00 ; ext_len = 46 (6 + 40)
    ; supported_versions (6B)
    mov word [rsp + 52], 0x2B00
    mov word [rsp + 54], 0x0200
    mov byte [rsp + 56], 0xFE
    mov byte [rsp + 57], 0xFC
    ; key_share (40B)
    mov word [rsp + 58], 0x3300
    mov word [rsp + 60], 0x2400 ; len = 36
    mov word [rsp + 62], 0x1D00 ; x25519
    mov word [rsp + 64], 0x2000 ; 32B
    lea rdi, [rsp + 66]
    lea rsi, [rbx + RTC_LOCAL_PUB]
    mov edx, 32
    call mem_copy

    ; Hash ServerHello (98B), snapshot TH2, derive HS keys
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, 98
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rsp + 320]
    call rtc_sha256_snapshot

    mov rdi, rbx
    lea rsi, [rsp + 320]
    call rtc_dtls_derive_hs_keys

    ; Pack Flight 2 into RTC_FLIGHT_BUF (r14 = write offset)
    xor r14d, r14d
    ; Record 1: ServerHello (epoch=0)
    lea rdi, [rbx + RTC_FLIGHT_BUF]
    mov sil, DTLS_CT_HANDSHAKE
    xor edx, edx
    mov rcx, [rbx + RTC_TX_SEQ_E0]
    inc qword [rbx + RTC_TX_SEQ_E0]
    mov r8, rsp
    mov r9d, 98
    sub rsp, 16
    mov qword [rsp], 0
    mov qword [rsp + 8], 0
    call rtc_dtls_wrap_record
    add rsp, 16
    add r14d, eax

    ; Record 2: Server Certificate (epoch=1, encrypted with s_hs_key/iv)
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 1                  ; msg_seq = 1
    call rtc_dtls_build_cert_msg
    mov r15d, eax               ; cert_msg_len (227)

    ; Hash Server Certificate, snapshot TH3
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, r15d
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rsp + 320]        ; TH3
    call rtc_sha256_snapshot

    lea rdi, [rbx + RTC_FLIGHT_BUF + r14]
    mov sil, DTLS_CT_HANDSHAKE
    mov edx, 1
    mov rcx, [rbx + RTC_TX_SEQ_E1]
    inc qword [rbx + RTC_TX_SEQ_E1]
    mov r8, rsp
    mov r9d, r15d
    lea rax, [rbx + RTC_S_HS_KEY]
    lea r10, [rbx + RTC_S_HS_IV]
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call rtc_dtls_wrap_record
    add rsp, 16
    add r14d, eax

    ; Record 3: Server Finished (msg_type=20, body=32B, total=44B)
    lea rdi, [rbx + RTC_S_HS_SECRET]
    lea rsi, [rel rtc_lbl_finished]
    mov edx, 8
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rsp + 352]         ; s_fin_key
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rsp + 352]        ; key = s_fin_key
    mov esi, 32
    lea rdx, [rsp + 320]        ; data = TH3
    mov ecx, 32
    lea r8, [rsp + 12]          ; verify_data directly into Finished body
    call hmac_sha256

    mov rdi, rsp
    mov sil, DTLS_HT_FINISHED
    mov edx, 32
    mov ecx, 2                  ; msg_seq = 2
    call rtc_write_hs_hdr

    ; Hash Server Finished (44B), snapshot TH4 into RTC_TH_AFTER_SFIN
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, 44
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_sha256_snapshot

    lea rdi, [rbx + RTC_FLIGHT_BUF + r14]
    mov sil, DTLS_CT_HANDSHAKE
    mov edx, 1
    mov rcx, [rbx + RTC_TX_SEQ_E1]
    inc qword [rbx + RTC_TX_SEQ_E1]
    mov r8, rsp
    mov r9d, 44
    lea rax, [rbx + RTC_S_HS_KEY]
    lea r10, [rbx + RTC_S_HS_IV]
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call rtc_dtls_wrap_record
    add rsp, 16
    add r14d, eax

    mov [rbx + RTC_FLIGHT_LEN], r14d

    ; Send Flight 2 UDP datagram
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, r14d
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto

    mov dword [rbx + RTC_DTLS_STAGE], 2
    call sys_now_us
    mov [rbx + RTC_LAST_TX_US], rax
    xor eax, eax
    jmp .done

.fail:
    mov eax, -1
.done:
    add rsp, 424
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; Internal: rtc_dtls_handle_flight2(rdi=peer, rsi=dg, edx=dg_len) -> eax = 0 ok, -1 fatal/mismatch
; Client parses ServerHello + encrypted ServerCert (strict SHA-256 FP check!) + ServerFin,
; derives app keys, and sends Flight 3 (encrypted ClientCert + ClientFin).
rtc_dtls_handle_flight2:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 456                ; [0..319] pt_buf, [320..351] th, [352..383] fin_key, [384..415] exp_vd, [416] dg_off
    ; 6 pushes = 48 + 8 = 56; + 456 = 512 (16B aligned!)

    mov rbx, rdi
    mov r12, rsi                ; dg
    mov r13d, edx               ; dg_len
    xor r14d, r14d              ; offset in dg

    ; --- Record 1: ServerHello (epoch=0, ct=22) ---
    cmp r13d, 13
    jb .ignore
    cmp byte [r12 + 0], DTLS_CT_HANDSHAKE
    jne .ignore
    cmp word [r12 + 3], 0       ; epoch 0
    jne .ignore
    movzx r15d, word [r12 + 11]
    rol r15w, 8
    lea eax, [r15d + 13]
    cmp eax, r13d
    ja .ignore
    mov r14d, eax               ; next record offset

    lea rbp, [r12 + 13]         ; ServerHello hs msg
    cmp r15d, 98
    jb .ignore
    cmp byte [rbp + 0], DTLS_HT_SERVER_HELLO
    jne .ignore
    cmp word [rbp + 62], 0x1D00 ; x25519
    jne .ignore
    cmp word [rbp + 64], 0x2000 ; 32B
    jne .ignore

    ; Extract server_pub[32] & compute X25519 shared secret
    lea rdi, [rbx + RTC_PEER_PUB]
    lea rsi, [rbp + 66]
    mov edx, 32
    call mem_copy

    lea rdi, [rbx + RTC_SHARED_SECRET]
    lea rsi, [rbx + RTC_LOCAL_PRIV]
    lea rdx, [rbx + RTC_PEER_PUB]
    call x25519_scalarmult

    lea rdi, [rbx + RTC_SHARED_SECRET]
    lea rsi, [rel rtc_zero32]
    mov edx, 32
    call rtc_ct_memeq
    test eax, eax
    jnz .fatal

    ; Hash ServerHello, snapshot TH2, derive HS keys
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rbp
    mov edx, r15d
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rsp + 320]
    call rtc_sha256_snapshot

    mov rdi, rbx
    lea rsi, [rsp + 320]
    call rtc_dtls_derive_hs_keys

    ; --- Record 2: Encrypted Server Certificate (epoch=1, ct=22) ---
    lea eax, [r14d + 13]
    cmp eax, r13d
    ja .fatal
    lea rdi, [r12 + r14]
    movzx ecx, word [rdi + 11]
    rol cx, 8
    lea esi, [ecx + 13]
    lea eax, [r14d + esi]
    cmp eax, r13d
    ja .fatal
    add r14d, esi               ; advance to Record 3
    lea rdx, [rbx + RTC_S_HS_KEY]
    lea rcx, [rbx + RTC_S_HS_IV]
    mov r8, rsp                 ; pt_buf
    call rtc_dtls_unwrap_record
    test rax, rax
    js .fatal
    mov r15d, eax               ; cert_msg_len

    ; STRICT SHA-256 FINGERPRINT VERIFICATION (FAIL CLOSED!)
    mov rdi, rbx
    mov rsi, rsp
    mov edx, r15d
    call rtc_dtls_verify_peer_cert
    test eax, eax
    js .fatal_ret               ; alert already sent, state=CLOSED!

    ; Hash Server Certificate, snapshot TH3
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, r15d
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rsp + 320]        ; TH3
    call rtc_sha256_snapshot

    ; --- Record 3: Encrypted Server Finished (epoch=1, ct=22) ---
    lea eax, [r14d + 13]
    cmp eax, r13d
    ja .fatal
    lea rdi, [r12 + r14]
    movzx ecx, word [rdi + 11]
    rol cx, 8
    lea esi, [ecx + 13]
    lea eax, [r14d + esi]
    cmp eax, r13d
    ja .fatal
    lea rdx, [rbx + RTC_S_HS_KEY]
    lea rcx, [rbx + RTC_S_HS_IV]
    mov r8, rsp
    call rtc_dtls_unwrap_record
    cmp rax, 44
    jne .fatal
    cmp byte [rsp + 0], DTLS_HT_FINISHED
    jne .fatal

    ; Verify Server Finished HMAC-SHA256
    lea rdi, [rbx + RTC_S_HS_SECRET]
    lea rsi, [rel rtc_lbl_finished]
    mov edx, 8
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rsp + 352]         ; s_fin_key
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rsp + 352]
    mov esi, 32
    lea rdx, [rsp + 320]        ; TH3
    mov ecx, 32
    lea r8, [rsp + 384]         ; expected verify_data
    call hmac_sha256

    lea rdi, [rsp + 12]
    lea rsi, [rsp + 384]
    mov edx, 32
    call rtc_ct_memeq
    test eax, eax
    jz .fatal

    ; Hash Server Finished, snapshot TH4 -> derive Application Traffic Keys!
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, 44
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_sha256_snapshot

    mov rdi, rbx
    lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_dtls_derive_app_keys

    ; --- Build & Send Flight 3: Encrypted Client Certificate + Client Finished ---
    xor r14d, r14d
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 1                  ; msg_seq = 1
    call rtc_dtls_build_cert_msg
    mov r15d, eax

    ; Hash Client Certificate, snapshot TH5
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, r15d
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rsp + 320]        ; TH5
    call rtc_sha256_snapshot

    lea rdi, [rbx + RTC_FLIGHT_BUF]
    mov sil, DTLS_CT_HANDSHAKE
    mov edx, 1
    mov rcx, [rbx + RTC_TX_SEQ_E1]
    inc qword [rbx + RTC_TX_SEQ_E1]
    mov r8, rsp
    mov r9d, r15d
    lea rax, [rbx + RTC_C_HS_KEY]
    lea r10, [rbx + RTC_C_HS_IV]
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call rtc_dtls_wrap_record
    add rsp, 16
    add r14d, eax

    ; Client Finished
    lea rdi, [rbx + RTC_C_HS_SECRET]
    lea rsi, [rel rtc_lbl_finished]
    mov edx, 8
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rsp + 352]         ; c_fin_key
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rsp + 352]
    mov esi, 32
    lea rdx, [rsp + 320]        ; TH5
    mov ecx, 32
    lea r8, [rsp + 12]
    call hmac_sha256

    mov rdi, rsp
    mov sil, DTLS_HT_FINISHED
    mov edx, 32
    mov ecx, 2                  ; msg_seq = 2
    call rtc_write_hs_hdr

    lea rdi, [rbx + RTC_FLIGHT_BUF + r14]
    mov sil, DTLS_CT_HANDSHAKE
    mov edx, 1
    mov rcx, [rbx + RTC_TX_SEQ_E1]
    inc qword [rbx + RTC_TX_SEQ_E1]
    mov r8, rsp
    mov r9d, 44
    lea rax, [rbx + RTC_C_HS_KEY]
    lea r10, [rbx + RTC_C_HS_IV]
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call rtc_dtls_wrap_record
    add rsp, 16
    add r14d, eax

    mov [rbx + RTC_FLIGHT_LEN], r14d

    ; Send Flight 3 UDP datagram
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, r14d
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto

    mov dword [rbx + RTC_DTLS_STAGE], 3 ; DTLS established!
    mov qword [rbx + RTC_LAST_TX_US], 0 ; trigger immediate SCTP INIT!
    xor eax, eax
    jmp .done

.ignore:
    xor eax, eax
    jmp .done

.fatal:
    mov rdi, rbx
    mov sil, 2                  ; fatal
    mov dl, 51                  ; decrypt_error
    call rtc_dtls_send_alert
    mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    mov dword [rbx + RTC_ERR_CODE], -1
.fatal_ret:
    mov eax, -1
.done:
    add rsp, 456
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; Internal: rtc_dtls_handle_flight3(rdi=peer, rsi=dg, edx=dg_len) -> eax = 0 ok, -1 fatal/mismatch
; Server verifies Client Certificate SHA-256 fingerprint + Client Finished, derives app keys.
rtc_dtls_handle_flight3:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 432                ; [0..319] pt_buf, [320..351] TH5, [352..383] c_fin_key, [384..415] exp_vd
    ; 5 pushes = 40 + 8 = 48; + 432 = 480 (16B aligned!)

    mov rbx, rdi
    mov r12, rsi
    mov r13d, edx
    xor r14d, r14d

    ; --- Record 1: Encrypted Client Certificate (epoch=1) ---
    cmp r13d, 13
    jb .ignore
    cmp word [r12 + 3], 0x0100  ; epoch 1 BE
    jne .ignore
    movzx ecx, word [r12 + 11]
    rol cx, 8
    lea esi, [ecx + 13]
    cmp esi, r13d
    ja .ignore
    mov r14d, esi

    mov rdi, r12
    lea rdx, [rbx + RTC_C_HS_KEY]
    lea rcx, [rbx + RTC_C_HS_IV]
    mov r8, rsp
    call rtc_dtls_unwrap_record
    test rax, rax
    js .fatal
    mov r15d, eax

    ; STRICT SHA-256 FINGERPRINT VERIFICATION (MUTUAL FAIL-CLOSED!)
    mov rdi, rbx
    mov rsi, rsp
    mov edx, r15d
    call rtc_dtls_verify_peer_cert
    test eax, eax
    js .fatal_ret

    ; Hash Client Certificate, snapshot TH5
    lea rdi, [rbx + RTC_TRANSCRIPT]
    mov rsi, rsp
    mov edx, r15d
    call sha256_update

    lea rdi, [rbx + RTC_TRANSCRIPT]
    lea rsi, [rsp + 320]        ; TH5
    call rtc_sha256_snapshot

    ; --- Record 2: Encrypted Client Finished (epoch=1) ---
    lea eax, [r14d + 13]
    cmp eax, r13d
    ja .fatal
    lea rdi, [r12 + r14]
    movzx ecx, word [rdi + 11]
    rol cx, 8
    lea esi, [ecx + 13]
    lea eax, [r14d + esi]
    cmp eax, r13d
    ja .fatal
    lea rdx, [rbx + RTC_C_HS_KEY]
    lea rcx, [rbx + RTC_C_HS_IV]
    mov r8, rsp
    call rtc_dtls_unwrap_record
    cmp rax, 44
    jne .fatal
    cmp byte [rsp + 0], DTLS_HT_FINISHED
    jne .fatal

    ; Verify Client Finished HMAC-SHA256
    lea rdi, [rbx + RTC_C_HS_SECRET]
    lea rsi, [rel rtc_lbl_finished]
    mov edx, 8
    xor ecx, ecx
    xor r8d, r8d
    lea r9, [rsp + 352]
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    lea rdi, [rsp + 352]
    mov esi, 32
    lea rdx, [rsp + 320]        ; TH5
    mov ecx, 32
    lea r8, [rsp + 384]
    call hmac_sha256

    lea rdi, [rsp + 12]
    lea rsi, [rsp + 384]
    mov edx, 32
    call rtc_ct_memeq
    test eax, eax
    jz .fatal

    ; Derive Application Traffic Keys from saved RTC_TH_AFTER_SFIN!
    mov rdi, rbx
    lea rsi, [rbx + RTC_TH_AFTER_SFIN]
    call rtc_dtls_derive_app_keys

    mov dword [rbx + RTC_DTLS_STAGE], 3 ; DTLS established!
    xor eax, eax
    jmp .done

.ignore:
    xor eax, eax
    jmp .done

.fatal:
    mov rdi, rbx
    mov sil, 2
    mov dl, 51
    call rtc_dtls_send_alert
    mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    mov dword [rbx + RTC_ERR_CODE], -1
.fatal_ret:
    mov eax, -1
.done:
    add rsp, 432
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; SECTION 5: SCTP over DTLS (RFC 4960) + DCEP (RFC 8832)
; ============================================================================

; Internal: rtc_send_sctp_pkt(rdi=peer, rsi=chunk_buf, edx=chunk_len, ecx=vtag) -> eax = 0 ok, -1 err
; Wraps chunk in 12-byte SCTP common header + CRC32c, encrypts in DTLS epoch=2 AppData, sends UDP.
rtc_send_sctp_pkt:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    sub rsp, 2320               ; [0..2319] sctp_pkt buffer; 5 pushes=40+8=48, +2320=2368 (16B aligned)

    mov rbx, rdi
    mov r12, rsi                ; chunk_buf
    mov r13d, edx               ; chunk_len
    mov r14d, ecx               ; vtag

    cmp r13d, 2280
    ja .fail

    ; 12-byte SCTP Common Header
    mov eax, [rbx + RTC_LOCAL_SCTP_PORT]
    rol ax, 8
    mov [rsp + 0], ax
    mov eax, [rbx + RTC_REMOTE_SCTP_PORT]
    rol ax, 8
    mov [rsp + 2], ax
    mov eax, r14d
    bswap eax
    mov [rsp + 4], eax
    mov dword [rsp + 8], 0      ; CRC32c placeholder = 0

    ; Copy chunk + zero pad to 4-byte multiple
    lea rdi, [rsp + 12]
    mov rsi, r12
    mov edx, r13d
    call mem_copy

    lea ebp, [r13d + 12]
.pad4:
    test ebp, 3
    jz .pad4_done
    mov byte [rsp + rbp], 0
    inc ebp
    jmp .pad4
.pad4_done:

    ; Compute CRC32c (little-endian per RFC 4960 Section 6.8 / RFC 3309)
    mov rdi, rsp
    mov esi, ebp
    call rtc_crc32c
    mov [rsp + 8], eax

    ; Select TX app key/iv (client uses c_ap, server uses s_ap)
    cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    je .use_cap
    lea rax, [rbx + RTC_S_AP_KEY]
    lea r10, [rbx + RTC_S_AP_IV]
    jmp .wrap
.use_cap:
    lea rax, [rbx + RTC_C_AP_KEY]
    lea r10, [rbx + RTC_C_AP_IV]
.wrap:
    lea rdi, [rbx + RTC_TX_BUF]
    mov sil, DTLS_CT_APPDATA
    mov edx, 2                  ; epoch 2
    mov rcx, [rbx + RTC_TX_SEQ_E2]
    inc qword [rbx + RTC_TX_SEQ_E2]
    mov r8, rsp
    mov r9d, ebp
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call rtc_dtls_wrap_record
    add rsp, 16

    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_TX_BUF]
    mov edx, eax
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    test rax, rax
    js .fail
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    add rsp, 2320
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; Internal: rtc_sctp_send_init(rdi=peer)
rtc_sctp_send_init:
    push rbx
    sub rsp, 32                 ; 20B INIT chunk; 8+8+32=48 (16B aligned)
    mov rbx, rdi
    mov byte [rsp + 0], SCTP_CHUNK_INIT
    mov byte [rsp + 1], 0
    mov word [rsp + 2], 0x1400          ; be16(20)
    mov eax, [rbx + RTC_LOCAL_VTAG]
    bswap eax
    mov [rsp + 4], eax
    mov dword [rsp + 8], 0x00000100     ; be32(65536) a_rwnd
    mov word [rsp + 12], 0x1000         ; be16(16) out streams
    mov word [rsp + 14], 0x1000         ; be16(16) in streams
    mov eax, [rbx + RTC_TX_TSN]
    bswap eax
    mov [rsp + 16], eax
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 20
    xor ecx, ecx                        ; INIT uses vtag=0
    call rtc_send_sctp_pkt
    add rsp, 32
    pop rbx
    ret

; Internal: rtc_sctp_send_init_ack(rdi=peer)
rtc_sctp_send_init_ack:
    push rbx
    sub rsp, 32                 ; 28B INIT_ACK chunk; 8+8+32=48 (16B aligned)
    mov rbx, rdi
    mov byte [rsp + 0], SCTP_CHUNK_INIT_ACK
    mov byte [rsp + 1], 0
    mov word [rsp + 2], 0x1C00          ; be16(28)
    mov eax, [rbx + RTC_LOCAL_VTAG]
    bswap eax
    mov [rsp + 4], eax
    mov dword [rsp + 8], 0x00000100     ; be32(65536)
    mov word [rsp + 12], 0x1000
    mov word [rsp + 14], 0x1000
    mov eax, [rbx + RTC_TX_TSN]
    bswap eax
    mov [rsp + 16], eax
    ; State Cookie Parameter (type=0x0007, len=8, value=peer_vtag)
    mov word [rsp + 20], 0x0700
    mov word [rsp + 22], 0x0800
    mov eax, [rbx + RTC_PEER_VTAG]
    bswap eax
    mov [rsp + 24], eax
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 28
    mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add rsp, 32
    pop rbx
    ret

; Internal: rtc_sctp_send_cookie_echo(rdi=peer)
rtc_sctp_send_cookie_echo:
    push rbx
    sub rsp, 48                 ; 4 + cookie_len (up to 32B); 8+8+48=64
    mov rbx, rdi
    mov ecx, [rbx + RTC_COOKIE_LEN]
    cmp ecx, 32
    jbe .ck_ok
    mov ecx, 32
.ck_ok:
    mov byte [rsp + 0], SCTP_CHUNK_COOKIE_ECHO
    mov byte [rsp + 1], 0
    lea eax, [ecx + 4]
    mov edx, eax
    rol ax, 8
    mov [rsp + 2], ax
    push rdx
    lea rdi, [rsp + 12]
    lea rsi, [rbx + RTC_COOKIE]
    mov edx, ecx
    call mem_copy
    pop rdx
    mov rdi, rbx
    mov rsi, rsp
    ; edx = 4 + cookie_len
    mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add rsp, 48
    pop rbx
    ret

; Internal: rtc_sctp_send_cookie_ack(rdi=peer)
rtc_sctp_send_cookie_ack:
    push rbx
    sub rsp, 16
    mov rbx, rdi
    mov byte [rsp + 0], SCTP_CHUNK_COOKIE_ACK
    mov byte [rsp + 1], 0
    mov word [rsp + 2], 0x0400          ; be16(4)
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 4
    mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add rsp, 16
    pop rbx
    ret

; Internal: rtc_sctp_send_sack(rdi=peer, esi=cum_tsn)
rtc_sctp_send_sack:
    push rbx
    sub rsp, 16
    mov rbx, rdi
    mov byte [rsp + 0], SCTP_CHUNK_SACK
    mov byte [rsp + 1], 0
    mov word [rsp + 2], 0x1000          ; be16(16)
    mov eax, esi
    bswap eax
    mov [rsp + 4], eax                  ; cumulative_tsn_ack
    mov dword [rsp + 8], 0x00000100     ; be32(65536) a_rwnd
    mov word [rsp + 12], 0              ; num_gap_ack_blocks = 0
    mov word [rsp + 14], 0              ; num_dup_tsns = 0
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 16
    mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    add rsp, 16
    pop rbx
    ret

; Internal: rtc_sctp_send_data(rdi=peer, rsi=payload, edx=payload_len, ecx=ppid) -> eax = 0 ok, -1 err
rtc_sctp_send_data:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 2248               ; [0..2239] DATA chunk; 4 pushes=32+8=40, +2248=2288 (16B aligned)

    mov rbx, rdi
    mov r12, rsi
    mov r13d, edx
    mov r14d, ecx

    cmp r13d, 2200
    ja .fail

    mov byte [rsp + 0], SCTP_CHUNK_DATA
    mov byte [rsp + 1], 0x03            ; B|E = single ordered reliable message
    lea eax, [r13d + 16]
    rol ax, 8
    mov [rsp + 2], ax
    ; TSN
    mov eax, [rbx + RTC_TX_TSN]
    inc dword [rbx + RTC_TX_TSN]
    bswap eax
    mov [rsp + 4], eax
    ; Stream ID = 0
    mov word [rsp + 8], 0
    ; Stream Sequence Number
    movzx eax, word [rbx + RTC_TX_SSN]
    inc word [rbx + RTC_TX_SSN]
    rol ax, 8
    mov [rsp + 10], ax
    ; PPID
    mov eax, r14d
    bswap eax
    mov [rsp + 12], eax

    ; Copy payload
    lea rdi, [rsp + 16]
    mov rsi, r12
    mov edx, r13d
    call mem_copy

    mov rdi, rbx
    mov rsi, rsp
    lea edx, [r13d + 16]
    mov ecx, [rbx + RTC_PEER_VTAG]
    call rtc_send_sctp_pkt
    jmp .done
.fail:
    mov eax, -1
.done:
    add rsp, 2248
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_dcep_send_open(rdi=peer)
rtc_dcep_send_open:
    push rbx
    push r12
    sub rsp, 88                 ; 12 + 64B label; 8+16+88=112 (16B aligned)
    mov rbx, rdi
    mov r12d, [rbx + RTC_CHAN_LABEL_LEN]
    cmp r12d, 64
    jbe .lb_ok
    mov r12d, 64
.lb_ok:
    mov byte [rsp + 0], DCEP_OPEN       ; 0x03 DATA_CHANNEL_OPEN
    mov byte [rsp + 1], 0x00            ; DATA_CHANNEL_RELIABLE
    mov word [rsp + 2], 0               ; priority
    mov dword [rsp + 4], 0              ; reliability param
    mov eax, r12d
    rol ax, 8
    mov [rsp + 8], ax                   ; label_len BE
    mov word [rsp + 10], 0              ; protocol_len = 0
    lea rdi, [rsp + 12]
    lea rsi, [rbx + RTC_CHAN_LABEL]
    mov edx, r12d
    call mem_copy

    mov rdi, rbx
    mov rsi, rsp
    lea edx, [r12d + 12]
    mov ecx, SCTP_PPID_DCEP
    call rtc_sctp_send_data
    add rsp, 88
    pop r12
    pop rbx
    ret

; Internal: rtc_dcep_send_ack(rdi=peer)
rtc_dcep_send_ack:
    push rbx
    sub rsp, 16
    mov rbx, rdi
    mov byte [rsp + 0], DCEP_ACK        ; 0x02 DATA_CHANNEL_ACK
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 1
    mov ecx, SCTP_PPID_DCEP
    call rtc_sctp_send_data
    add rsp, 16
    pop rbx
    ret

; Internal: rtc_handle_sctp(rdi=peer, rsi=pkt, edx=pkt_len)
rtc_handle_sctp:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdi
    mov r12, rsi
    mov r13d, edx

    cmp r13d, 16
    jb .done

    ; Verify CRC32c checksum (little-endian at offset 8)
    mov r14d, [r12 + 8]         ; saved checksum
    mov dword [r12 + 8], 0
    mov rdi, r12
    mov esi, r13d
    call rtc_crc32c
    mov [r12 + 8], r14d         ; restore
    cmp eax, r14d
    jne .done                   ; bad CRC32c -> drop!

    ; Extract vtag (BE) & chunk header at offset 12
    mov r14d, [r12 + 4]
    bswap r14d                  ; pkt_vtag
    movzx eax, byte [r12 + 12]  ; chunk_type
    movzx r15d, word [r12 + 14]
    rol r15w, 8                 ; chunk_len
    lea ecx, [r15d + 12]
    cmp ecx, r13d
    ja .done

    cmp al, SCTP_CHUNK_INIT
    je .on_init
    ; All non-INIT chunks must match local_vtag
    cmp r14d, [rbx + RTC_LOCAL_VTAG]
    jne .done

    cmp al, SCTP_CHUNK_INIT_ACK
    je .on_init_ack
    cmp al, SCTP_CHUNK_COOKIE_ECHO
    je .on_cookie_echo
    cmp al, SCTP_CHUNK_COOKIE_ACK
    je .on_cookie_ack
    cmp al, SCTP_CHUNK_DATA
    je .on_data
    jmp .done                   ; SACK or other -> ok

.on_init:
    cmp r15d, 20
    jb .done
    mov eax, [r12 + 16]         ; initiate_tag
    bswap eax
    test eax, eax
    jz .done
    mov [rbx + RTC_PEER_VTAG], eax
    mov eax, [r12 + 28]         ; initial_tsn
    bswap eax
    mov [rbx + RTC_RX_TSN], eax
    cmp dword [rbx + RTC_SCTP_STAGE], 2
    jae .send_ia
    mov dword [rbx + RTC_SCTP_STAGE], 2
.send_ia:
    mov rdi, rbx
    call rtc_sctp_send_init_ack
    jmp .done

.on_init_ack:
    cmp r15d, 28
    jb .done
    mov eax, [r12 + 16]
    bswap eax
    test eax, eax
    jz .done
    mov [rbx + RTC_PEER_VTAG], eax
    mov eax, [r12 + 28]
    bswap eax
    mov [rbx + RTC_RX_TSN], eax
    ; Extract State Cookie param (type 0x0007 at offset 32)
    movzx ecx, word [r12 + 34]
    rol cx, 8
    cmp ecx, 4
    jb .done
    sub ecx, 4
    cmp ecx, 32
    jbe .ck_sz
    mov ecx, 32
.ck_sz:
    mov [rbx + RTC_COOKIE_LEN], ecx
    lea rdi, [rbx + RTC_COOKIE]
    lea rsi, [r12 + 36]
    mov edx, ecx
    call mem_copy
    mov dword [rbx + RTC_SCTP_STAGE], 2
    mov rdi, rbx
    call rtc_sctp_send_cookie_echo
    call sys_now_us
    mov [rbx + RTC_LAST_TX_US], rax
    jmp .done

.on_cookie_echo:
    mov dword [rbx + RTC_SCTP_STAGE], 3
    mov rdi, rbx
    call rtc_sctp_send_cookie_ack
    jmp .done

.on_cookie_ack:
    mov dword [rbx + RTC_SCTP_STAGE], 3
    cmp dword [rbx + RTC_DCEP_STAGE], 0
    jne .done
    mov dword [rbx + RTC_DCEP_STAGE], 1
    mov rdi, rbx
    call rtc_dcep_send_open
    call sys_now_us
    mov [rbx + RTC_LAST_TX_US], rax
    jmp .done

.on_data:
    cmp r15d, 16
    jb .done
    ; Extract TSN (at +16), PPID (at +24), user_data (at +28, len = chunk_len - 16)
    mov eax, [r12 + 16]
    bswap eax
    mov [rbx + RTC_RX_TSN], eax
    ; Always send SACK
    mov rdi, rbx
    mov esi, eax
    call rtc_sctp_send_sack

    mov eax, [r12 + 24]
    bswap eax                   ; PPID
    lea edx, [r15d - 16]        ; user_data_len
    lea rsi, [r12 + 28]         ; user_data_ptr

    cmp eax, SCTP_PPID_DCEP
    je .on_dcep
    cmp eax, SCTP_PPID_STRING
    je .on_app_msg
    cmp eax, SCTP_PPID_BINARY
    je .on_app_msg
    jmp .done

.on_dcep:
    test edx, edx
    jz .done
    movzx ecx, byte [rsi]
    cmp cl, DCEP_OPEN
    je .on_dcep_open
    cmp cl, DCEP_ACK
    je .on_dcep_ack
    jmp .done

.on_dcep_open:
    ; Parse label if present (bytes 8..9 BE label_len, bytes 12.. label)
    cmp edx, 12
    jb .send_dcep_ack
    movzx eax, word [rsi + 8]
    rol ax, 8
    lea ecx, [eax + 12]
    cmp ecx, edx
    ja .send_dcep_ack
    cmp eax, 64
    jbe .dl_ok
    mov eax, 64
.dl_ok:
    test eax, eax
    jz .send_dcep_ack
    mov [rbx + RTC_CHAN_LABEL_LEN], eax
    push rsi
    lea rdi, [rbx + RTC_CHAN_LABEL]
    add rsi, 12
    mov edx, eax
    call mem_copy
    pop rsi
    cmp dword [rbx + RTC_CHAN_COUNT], 0
    jne .send_dcep_ack
    mov dword [rbx + RTC_CHAN_COUNT], 1
.send_dcep_ack:
    mov dword [rbx + RTC_SCTP_STAGE], 3
    mov dword [rbx + RTC_DCEP_STAGE], 2
    mov dword [rbx + RTC_STATE], RTC_ST_OPEN
    mov rdi, rbx
    call rtc_dcep_send_ack
    jmp .done

.on_dcep_ack:
    mov dword [rbx + RTC_DCEP_STAGE], 2
    mov dword [rbx + RTC_STATE], RTC_ST_OPEN
    jmp .done

.on_app_msg:
    ; Enqueue application message for webrtc_recv()
    mov rdi, rbx
    ; rsi = user_data_ptr, edx = user_data_len
    call rtc_rxq_push

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; SECTION 6: UDP Demultiplexer, Retransmit Driver & Public WebRTC API
; ============================================================================

; Internal: rtc_process_udp_rx(rdi=peer) -> eax = 0 ok, -1 fatal error
; Drains all available UDP packets (non-blocking) and dispatches STUN / DTLS / SCTP.
rtc_process_udp_rx:
    push rbx
    push r12
    push r13
    sub rsp, 2400               ; [0..15] src_sa, [16..19] sa_len, [32..2383] dtls_pt
    ; 3 pushes=24+8=32, +2400=2432 (16B aligned)
    mov rbx, rdi

.rx_loop:
    mov dword [rsp + 16], 16
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_RX_BUF]
    mov edx, RTC_IO_MAX
    mov ecx, RTC_MSG_DONTWAIT
    mov r8, rsp                 ; src_sa
    lea r9, [rsp + 16]          ; &sa_len
    call sys_recvfrom
    test rax, rax
    jle .done_ok                ; EAGAIN or empty

    mov r12d, eax               ; pkt_len
    lea r13, [rbx + RTC_RX_BUF]
    movzx eax, byte [r13]

    ; RFC 7983 demultiplexing by first byte:
    ;   0..3     -> STUN
    ;   20..63   -> DTLS
    ;   128..191 -> SRTP / RTP
    cmp al, 3
    jbe .dispatch_stun
    cmp al, DTLS_CT_ALERT
    je .dispatch_alert
    cmp al, DTLS_CT_HANDSHAKE
    je .dispatch_hs
    cmp al, DTLS_CT_APPDATA
    je .dispatch_app
    cmp al, 128
    jb .rx_loop
    cmp al, 191
    jbe .dispatch_srtp
    jmp .rx_loop

.dispatch_srtp:
    mov rdi, rbx
    mov rsi, r13
    mov edx, r12d
    call rtc_handle_srtp
    ; Stop draining if a complete VP8 frame is ready or an SRTP auth error fired
    mov eax, [rbx + RTC_PEER_ID]
    shl rax, RTC_VID_SHIFT
    lea rcx, [rel g_rtc_vid]
    add rax, rcx
    cmp dword [rax + VID_HAS_READY], 0
    jne .done_ok
    cmp dword [rax + VID_LAST_AUTH_ERR], 0
    jne .done_ok
    jmp .rx_loop

.dispatch_stun:
    mov rdi, rbx
    mov rsi, r13
    mov edx, r12d
    mov rcx, rsp                ; src_sa
    call rtc_handle_stun
    jmp .rx_loop

.dispatch_alert:
    cmp r12d, 15
    jb .rx_loop
    cmp byte [r13 + 13], 2      ; fatal alert level
    jne .rx_loop
    mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    mov dword [rbx + RTC_ERR_CODE], -1
    mov eax, -1
    jmp .ret

.dispatch_hs:
    cmp r12d, 13
    jb .rx_loop
    cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    je .hs_as_client

    ; Server handling DTLS handshake records:
    movzx eax, word [r13 + 3]
    rol ax, 8                   ; epoch
    test eax, eax
    jnz .srv_e1
    ; Epoch 0: ClientHello
    cmp dword [rbx + RTC_DTLS_STAGE], 0
    je .srv_f1
    cmp dword [rbx + RTC_DTLS_STAGE], 2
    jne .rx_loop
    ; Retransmit cached Flight 2
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, [rbx + RTC_FLIGHT_LEN]
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    jmp .rx_loop
.srv_f1:
    movzx edx, word [r13 + 11]
    rol dx, 8
    lea eax, [edx + 13]
    cmp eax, r12d
    ja .rx_loop
    mov rdi, rbx
    lea rsi, [r13 + 13]
    call rtc_dtls_handle_flight1
    jmp .rx_loop

.srv_e1:
    cmp dword [rbx + RTC_DTLS_STAGE], 2
    jne .rx_loop
    mov rdi, rbx
    mov rsi, r13
    mov edx, r12d
    call rtc_dtls_handle_flight3
    test eax, eax
    js .ret                     ; fingerprint mismatch -> fail closed!
    jmp .rx_loop

.hs_as_client:
    cmp dword [rbx + RTC_DTLS_STAGE], 1
    je .cli_f2
    cmp dword [rbx + RTC_DTLS_STAGE], 3
    jne .rx_loop
    ; Peer retransmitted Flight 2 -> resend cached Flight 3
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, [rbx + RTC_FLIGHT_LEN]
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    jmp .rx_loop
.cli_f2:
    mov rdi, rbx
    mov rsi, r13
    mov edx, r12d
    call rtc_dtls_handle_flight2
    test eax, eax
    js .ret                     ; fingerprint mismatch -> fail closed!
    jmp .rx_loop

.dispatch_app:
    cmp dword [rbx + RTC_DTLS_STAGE], 3
    jne .rx_loop
    ; Decrypt epoch=2 DTLS Application Data using peer's app key/iv
    cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    je .dec_srv_app
    lea rdx, [rbx + RTC_C_AP_KEY]
    lea rcx, [rbx + RTC_C_AP_IV]
    jmp .do_dec_app
.dec_srv_app:
    lea rdx, [rbx + RTC_S_AP_KEY]
    lea rcx, [rbx + RTC_S_AP_IV]
.do_dec_app:
    mov rdi, r13
    mov esi, r12d
    lea r8, [rsp + 32]
    call rtc_dtls_unwrap_record
    test rax, rax
    js .rx_loop                 ; AEAD auth failure -> drop!

    mov rdi, rbx
    lea rsi, [rsp + 32]
    mov edx, eax
    call rtc_handle_sctp
    jmp .rx_loop

.done_ok:
    xor eax, eax
.ret:
    add rsp, 2400
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_drive_tx(rdi=peer) - Drives initial sends & timed retransmissions
rtc_drive_tx:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi

    call sys_now_us
    mov r12, rax
    mov rcx, [rbx + RTC_LAST_TX_US]
    test rcx, rcx
    jz .do_tx
    sub rax, rcx
    cmp rax, RTC_RETX_US
    jb .done

.do_tx:
    mov [rbx + RTC_LAST_TX_US], r12

    ; Stage 1: ICE STUN Binding Request until valid response received
    cmp dword [rbx + RTC_ICE_GOT_RESP], 0
    jne .chk_dtls
    mov rdi, rbx
    call rtc_send_stun_request
    jmp .done

.chk_dtls:
    cmp dword [rbx + RTC_DTLS_STAGE], 3
    je .chk_sctp

    cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    jne .srv_dtls_retx

    ; Client DTLS
    cmp dword [rbx + RTC_DTLS_STAGE], 0
    jne .cli_f1_retx
    mov rdi, rbx
    call rtc_dtls_send_flight1
    jmp .done
.cli_f1_retx:
    ; Retransmit cached Flight 1
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, [rbx + RTC_FLIGHT_LEN]
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    jmp .done

.srv_dtls_retx:
    cmp dword [rbx + RTC_DTLS_STAGE], 2
    jne .done
    ; Retransmit cached Flight 2
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, [rbx + RTC_FLIGHT_LEN]
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    jmp .done

.chk_sctp:
    ; Client initiates SCTP 4-way handshake + DCEP OPEN
    cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    jne .done
    mov eax, [rbx + RTC_SCTP_STAGE]
    cmp eax, 0
    je .send_init
    cmp eax, 1
    je .retx_f3_init
    cmp eax, 2
    je .retx_cookie
    ; SCTP established -> DCEP
    cmp dword [rbx + RTC_DCEP_STAGE], 2
    jae .done
    mov dword [rbx + RTC_DCEP_STAGE], 1
    mov rdi, rbx
    call rtc_dcep_send_open
    jmp .done

.send_init:
    mov dword [rbx + RTC_SCTP_STAGE], 1
    mov rdi, rbx
    call rtc_sctp_send_init
    jmp .done

.retx_f3_init:
    ; Retransmit Flight 3 (in case server missed it) + SCTP INIT
    mov edi, [rbx + RTC_FD]
    lea rsi, [rbx + RTC_FLIGHT_BUF]
    mov edx, [rbx + RTC_FLIGHT_LEN]
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    mov rdi, rbx
    call rtc_sctp_send_init
    jmp .done

.retx_cookie:
    mov rdi, rbx
    call rtc_sctp_send_cookie_echo

.done:
    add rsp, 8
    pop r12
    pop rbx
    ret

; ============================================================================
; PUBLIC API EXPORTS
; ============================================================================

; ----------------------------------------------------------------------------
; webrtc_create_peer() -> eax = peer_id (0..3, or -1 if full/error)
; ----------------------------------------------------------------------------
webrtc_create_peer:
    push rbx
    push r12
    push r13
    sub rsp, 48                 ; [0..15] sa, [16..19] sa_len, [20..35] rand16; 3 pushes=24+8=32, +48=80
    ; Find free slot
    xor r12d, r12d
    lea r13, [rel g_rtc_peers]
.find_slot:
    cmp r12d, RTC_MAX_PEERS
    jae .fail
    cmp dword [r13 + RTC_ACTIVE], 0
    je .got_slot
    add r13, RTC_PEER_SIZE
    inc r12d
    jmp .find_slot

.got_slot:
    ; Zero entire 16 KB slot
    mov rdi, r13
    mov esi, RTC_PEER_SIZE
    call mem_zero

    mov dword [r13 + RTC_FD], -1
    mov dword [r13 + RTC_STATE], RTC_ST_NEW
    mov dword [r13 + RTC_LOCAL_SCTP_PORT], 5000
    mov dword [r13 + RTC_REMOTE_SCTP_PORT], 5000

    ; Create raw UDP socket: socket(AF_INET, SOCK_DGRAM, 0)
    mov edi, AF_INET
    mov esi, SOCK_DGRAM
    xor edx, edx
    call sys_socket
    test rax, rax
    js .fail
    mov ebx, eax                ; fd
    mov [r13 + RTC_FD], ebx

    ; Set O_NONBLOCK
    mov edi, ebx
    mov esi, F_GETFL
    xor edx, edx
    call sys_fcntl
    test rax, rax
    js .fail_close
    mov edi, ebx
    mov esi, F_SETFL
    mov edx, eax
    or  edx, O_NONBLOCK
    call sys_fcntl

    ; Bind to 127.0.0.1:0 (ephemeral port)
    mov word [rsp + 0], AF_INET
    mov word [rsp + 2], 0
    mov dword [rsp + 4], 0x0100007F     ; 127.0.0.1 network order
    mov qword [rsp + 8], 0
    mov edi, ebx
    mov rsi, rsp
    mov edx, 16
    call sys_bind
    test rax, rax
    js .fail_close

    ; Discover exact ephemeral UDP port via getsockname(51)
    mov dword [rsp + 16], 16
    mov edi, ebx
    mov rsi, rsp
    lea rdx, [rsp + 16]
    call rtc_getsockname
    test rax, rax
    js .fail_close

    mov eax, [rsp + 4]
    mov [r13 + RTC_LOCAL_IP], eax
    movzx eax, word [rsp + 2]
    rol ax, 8                   ; host byte order
    mov [r13 + RTC_LOCAL_PORT], eax

    ; Generate ICE credentials (ufrag: 4B -> 8 hex, pwd: 12B -> 24 hex)
    lea rdi, [rsp + 20]
    mov esi, 16
    xor edx, edx
    call sys_getrandom

    lea rdi, [r13 + RTC_LOCAL_UFRAG]
    lea rsi, [rsp + 20]
    mov edx, 4
    call rtc_hex_encode_lower

    lea rdi, [r13 + RTC_LOCAL_PWD]
    lea rsi, [rsp + 24]
    mov edx, 12
    call rtc_hex_encode_lower

    ; Generate STUN txn id (12B), SDP session id (8B), SCTP vtag & init TSN
    lea rdi, [r13 + RTC_STUN_TXID]
    mov esi, 12
    xor edx, edx
    call sys_getrandom

    lea rdi, [r13 + RTC_SESS_ID]
    mov esi, 8
    xor edx, edx
    call sys_getrandom
    ; Keep session id positive 62-bit integer
    mov rax, [r13 + RTC_SESS_ID]
    mov rcx, 0x3FFFFFFFFFFFFFFF
    and rax, rcx
    or  rax, 1000000000
    mov [r13 + RTC_SESS_ID], rax

    lea rdi, [r13 + RTC_LOCAL_VTAG]
    mov esi, 8                  ; vtag(4) + tx_tsn(4)
    xor edx, edx
    call sys_getrandom
    or  dword [r13 + RTC_LOCAL_VTAG], 1

    ; Default DataChannel label = "data"
    lea rdi, [r13 + RTC_CHAN_LABEL]
    lea rsi, [rel rtc_default_label]
    mov edx, 4
    call mem_copy
    mov dword [r13 + RTC_CHAN_LABEL_LEN], 4

    ; Generate ephemeral X25519 keypair
    lea rdi, [r13 + RTC_LOCAL_PRIV]
    mov esi, 32
    xor edx, edx
    call sys_getrandom

    lea rdi, [r13 + RTC_LOCAL_PUB]
    lea rsi, [r13 + RTC_LOCAL_PRIV]
    call x25519_base

    ; Build self-signed DER X.509 cert + compute SHA-256 fingerprint
    mov rdi, r13
    call rtc_build_self_signed_cert

    ; Store peer_id and clear per-peer video/SRTP state
    mov [r13 + RTC_PEER_ID], r12d
    mov eax, r12d
    shl rax, RTC_VID_SHIFT
    lea rdi, [rel g_rtc_vid]
    add rdi, rax
    push rdi
    mov esi, RTC_VID_SIZE
    call mem_zero
    pop rdi
    mov dword [rdi + VID_RX_MAX_SEQ], -1

    mov dword [r13 + RTC_ACTIVE], 1
    mov eax, r12d
    jmp .ret

.fail_close:
    mov edi, ebx
    call sys_close
    mov dword [r13 + RTC_FD], -1
.fail:
    mov rax, -1
.ret:
    add rsp, 48
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_create_offer(edi=peer_id, rsi=sdp_out, edx=sdp_cap) -> rax = sdp_len
; ----------------------------------------------------------------------------
webrtc_create_offer:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax
    mov dword [rbx + RTC_IS_OFFERER], 1
    mov rdi, rbx
    mov rsi, r12
    mov edx, r13d
    mov ecx, 1                  ; is_offer = 1 (a=setup:actpass)
    call rtc_format_sdp
    jmp .ret
.fail:
    mov rax, -1
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_create_answer(edi=peer_id, rsi=sdp_out, edx=sdp_cap) -> rax = sdp_len
; ----------------------------------------------------------------------------
webrtc_create_answer:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax
    mov dword [rbx + RTC_IS_OFFERER], 0
    mov rdi, rbx
    mov rsi, r12
    mov edx, r13d
    xor ecx, ecx                ; is_offer = 0 (a=setup:active)
    call rtc_format_sdp
    jmp .ret
.fail:
    mov rax, -1
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_set_remote_desc(edi=peer_id, rsi=sdp_ptr, edx=sdp_len) -> eax = 0 ok, -1 err
; Parses remote SDP: ice-ufrag, ice-pwd, fingerprint:sha-256, setup, sctp-port, candidate.
; ----------------------------------------------------------------------------
webrtc_set_remote_desc:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [0..7] num_tmp, [8..11] fallback_ip, [12..15] fallback_port
    ; 6 pushes=48+8=56, +24=80 (16B aligned)

    mov r12, rsi                ; sdp_ptr
    mov r13d, edx               ; sdp_len
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax                ; peer

    mov dword [rsp + 8], 0      ; fallback_ip
    mov dword [rsp + 12], 0     ; fallback_port
    mov dword [rbx + RTC_HAS_REMOTE_FP], 0
    mov dword [rbx + RTC_REMOTE_UFRAG_LEN], 0
    mov dword [rbx + RTC_REMOTE_PWD_LEN], 0
    mov dword [rbx + RTC_REMOTE_IP], 0
    mov dword [rbx + RTC_REMOTE_PORT], 0
    mov dword [rbx + RTC_REMOTE_SETUP], 0

    xor r14, r14                ; pos = 0
.line_lp:
    cmp r14, r13
    jae .parse_done
    ; Find end of line (\r or \n)
    mov r15, r14                ; line_start
.find_eol:
    cmp r14, r13
    jae .eol_found
    mov al, [r12 + r14]
    cmp al, 10
    je .eol_found
    cmp al, 13
    je .eol_found
    inc r14
    jmp .find_eol
.eol_found:
    mov rbp, r14
    sub rbp, r15                ; rbp = line_len
    ; Skip \r and \n for next iteration
.skip_nl:
    cmp r14, r13
    jae .process_line
    mov al, [r12 + r14]
    cmp al, 10
    je .sn_inc
    cmp al, 13
    je .sn_inc
    jmp .process_line
.sn_inc:
    inc r14
    jmp .skip_nl

.process_line:
    ; Line is at [r12 + r15], len = rbp
    ; 1. "a=ice-ufrag:" (12B)
    cmp rbp, 12
    jbe .chk_pwd
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_ufrag]
    mov edx, 12
    call str_casecmp
    test rax, rax
    jnz .chk_pwd
    lea rcx, [rbp - 12]
    cmp rcx, 31
    jbe .uf_len
    mov ecx, 31
.uf_len:
    mov [rbx + RTC_REMOTE_UFRAG_LEN], ecx
    lea rdi, [rbx + RTC_REMOTE_UFRAG]
    lea rsi, [r12 + r15 + 12]
    mov rdx, rcx
    call mem_copy
    jmp .line_lp

.chk_pwd:
    ; 2. "a=ice-pwd:" (10B)
    cmp rbp, 10
    jbe .chk_fp
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_pwd]
    mov edx, 10
    call str_casecmp
    test rax, rax
    jnz .chk_fp
    lea rcx, [rbp - 10]
    cmp rcx, 63
    jbe .pw_len
    mov ecx, 63
.pw_len:
    mov [rbx + RTC_REMOTE_PWD_LEN], ecx
    lea rdi, [rbx + RTC_REMOTE_PWD]
    lea rsi, [r12 + r15 + 10]
    mov rdx, rcx
    call mem_copy
    jmp .line_lp

.chk_fp:
    ; 3. "a=fingerprint:sha-256 " (22B)
    cmp rbp, 22
    jbe .chk_setup
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_fp]
    mov edx, 22
    call str_casecmp
    test rax, rax
    jnz .chk_setup
    lea rdi, [r12 + r15 + 22]
    lea rsi, [rbp - 22]
    lea rdx, [rbx + RTC_REMOTE_FP]
    call rtc_parse_fp
    test eax, eax
    js .fail
    mov dword [rbx + RTC_HAS_REMOTE_FP], 1
    jmp .line_lp

.chk_setup:
    ; 4. "a=setup:" (8B)
    cmp rbp, 8
    jbe .chk_sctp
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_setup]
    mov edx, 8
    call str_casecmp
    test rax, rax
    jnz .chk_setup_end
    lea rcx, [rbp - 8]
    cmp rcx, 7
    jb .chk_s_act
    lea rdi, [r12 + r15 + 8]
    lea rsi, [rel sdp_v_actpass]
    mov edx, 7
    call str_casecmp
    test rax, rax
    jnz .chk_s_pas
    mov dword [rbx + RTC_REMOTE_SETUP], 3
    jmp .line_lp
.chk_s_pas:
    lea rdi, [r12 + r15 + 8]
    lea rsi, [rel sdp_v_passive]
    mov edx, 7
    call str_casecmp
    test rax, rax
    jnz .chk_s_act
    mov dword [rbx + RTC_REMOTE_SETUP], 2
    jmp .line_lp
.chk_s_act:
    lea rcx, [rbp - 8]
    cmp rcx, 6
    jb .line_lp
    lea rdi, [r12 + r15 + 8]
    lea rsi, [rel sdp_v_active]
    mov edx, 6
    call str_casecmp
    test rax, rax
    jnz .line_lp
    mov dword [rbx + RTC_REMOTE_SETUP], 1
    jmp .line_lp
.chk_setup_end:

.chk_sctp:
    ; 5. "a=sctp-port:" (12B)
    cmp rbp, 12
    jbe .chk_cand
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_sctp]
    mov edx, 12
    call str_casecmp
    test rax, rax
    jnz .chk_cand
    lea rdi, [r12 + r15 + 12]
    lea rsi, [rbp - 12]
    mov rdx, rsp
    call dec_to_i64
    mov eax, [rsp]
    test eax, eax
    jle .line_lp
    cmp eax, 65535
    ja .line_lp
    mov [rbx + RTC_REMOTE_SCTP_PORT], eax
    jmp .line_lp

.chk_cand:
    ; 6. "a=candidate:" (12B): foundation comp proto prio ip port typ ...
    cmp rbp, 12
    jbe .chk_mapp
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_cand]
    mov edx, 12
    call str_casecmp
    test rax, rax
    jnz .chk_mapp

    ; Skip 4 space-separated tokens to reach token 4 (IP) and token 5 (port)
    lea r8, [r12 + r15 + 12]    ; cur
    lea r9, [r12 + r15]
    add r9, rbp                 ; end
    xor ecx, ecx                ; tokens skipped = 0
.cand_tok:
    cmp ecx, 4
    je .cand_ip
    ; Skip non-space
.ct_ns:
    cmp r8, r9
    jae .line_lp
    cmp byte [r8], ' '
    je .ct_sp
    inc r8
    jmp .ct_ns
    ; Skip space
.ct_sp:
    cmp r8, r9
    jae .line_lp
    cmp byte [r8], ' '
    jne .ct_next
    inc r8
    jmp .ct_sp
.ct_next:
    inc ecx
    jmp .cand_tok

.cand_ip:
    ; Token 4 = IPv4
    mov rdi, r8
.ci_end:
    cmp r8, r9
    jae .line_lp
    cmp byte [r8], ' '
    je .ci_parse
    inc r8
    jmp .ci_end
.ci_parse:
    mov rsi, r8
    sub rsi, rdi
    lea rdx, [rbx + RTC_REMOTE_IP]
    push r8
    push r9
    call rtc_parse_ipv4
    pop r9
    pop r8
    test eax, eax
    js .line_lp
    ; Skip spaces before port
.cp_sp:
    cmp r8, r9
    jae .line_lp
    cmp byte [r8], ' '
    jne .cp_parse
    inc r8
    jmp .cp_sp
.cp_parse:
    mov rdi, r8
    mov rsi, r9
    sub rsi, r8
    mov rdx, rsp
    call dec_to_i64
    mov eax, [rsp]
    test eax, eax
    jle .line_lp
    cmp eax, 65535
    ja .line_lp
    mov [rbx + RTC_REMOTE_PORT], eax
    jmp .line_lp

.chk_mapp:
    ; Fallback: "m=application <port>" (14B)
    cmp rbp, 14
    jbe .chk_conn
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_mapp]
    mov edx, 14
    call str_casecmp
    test rax, rax
    jnz .chk_conn
    lea rdi, [r12 + r15 + 14]
    lea rsi, [rbp - 14]
    mov rdx, rsp
    call dec_to_i64
    mov eax, [rsp]
    test eax, eax
    jle .line_lp
    cmp eax, 65535
    ja .line_lp
    mov [rsp + 12], eax
    jmp .line_lp

.chk_conn:
    ; Fallback: "c=IN IP4 <ip>" (9B)
    cmp rbp, 9
    jbe .chk_mvid
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_conn]
    mov edx, 9
    call str_casecmp
    test rax, rax
    jnz .chk_mvid
    lea rdi, [r12 + r15 + 9]
    lea rsi, [rbp - 9]
    lea rdx, [rsp + 8]
    call rtc_parse_ipv4
    jmp .line_lp

.chk_mvid:
    ; Video track: "m=video " (8B) or "a=rtpmap:96 VP8" (15B)
    cmp rbp, 8
    jb .line_lp
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_mvid]
    mov edx, 8
    call str_casecmp
    test rax, rax
    jz .got_vid_sdp
    cmp rbp, 15
    jb .line_lp
    lea rdi, [r12 + r15]
    lea rsi, [rel sdp_k_rtpmap96]
    mov edx, 15
    call str_casecmp
    test rax, rax
    jnz .line_lp
.got_vid_sdp:
    mov dword [rbx + RTC_VIDEO_EN], 1
    mov eax, [rbx + RTC_PEER_ID]
    shl rax, RTC_VID_SHIFT
    lea rcx, [rel g_rtc_vid]
    mov dword [rcx + rax + VID_REMOTE_VIDEO], 1
    jmp .line_lp

.parse_done:
    ; Apply fallback IP/port if no a=candidate was provided
    cmp dword [rbx + RTC_REMOTE_IP], 0
    jne .chk_fb_port
    mov eax, [rsp + 8]
    mov [rbx + RTC_REMOTE_IP], eax
.chk_fb_port:
    cmp dword [rbx + RTC_REMOTE_PORT], 0
    jne .validate
    mov eax, [rsp + 12]
    mov [rbx + RTC_REMOTE_PORT], eax

.validate:
    ; Mandatory fields: SHA-256 fingerprint, IP, port, ice-ufrag, ice-pwd
    cmp dword [rbx + RTC_HAS_REMOTE_FP], 1
    jne .fail
    cmp dword [rbx + RTC_REMOTE_IP], 0
    je .fail
    cmp dword [rbx + RTC_REMOTE_PORT], 0
    je .fail
    cmp dword [rbx + RTC_REMOTE_UFRAG_LEN], 0
    je .fail
    cmp dword [rbx + RTC_REMOTE_PWD_LEN], 0
    je .fail

    ; Build remote sockaddr_in
    mov word [rbx + RTC_REMOTE_SA + 0], AF_INET
    mov eax, [rbx + RTC_REMOTE_PORT]
    rol ax, 8
    mov [rbx + RTC_REMOTE_SA + 2], ax
    mov eax, [rbx + RTC_REMOTE_IP]
    mov [rbx + RTC_REMOTE_SA + 4], eax
    mov qword [rbx + RTC_REMOTE_SA + 8], 0

    ; Determine DTLS role (client vs server)
    mov eax, [rbx + RTC_REMOTE_SETUP]
    cmp eax, 1                  ; remote is active -> we are passive server
    je .role_server
    cmp eax, 2                  ; remote is passive -> we are active client
    je .role_client
    ; remote is actpass (or unset): if we did NOT create offer -> we are active client
    cmp dword [rbx + RTC_IS_OFFERER], 0
    je .role_client
    ; Tie-break if both actpass: compare fingerprints
    lea rdi, [rbx + RTC_LOCAL_FP]
    lea rsi, [rbx + RTC_REMOTE_FP]
    mov edx, 32
    call mem_cmp
    test rax, rax
    jg .role_client
.role_server:
    mov dword [rbx + RTC_IS_DTLS_CLIENT], 0
    jmp .role_ok
.role_client:
    mov dword [rbx + RTC_IS_DTLS_CLIENT], 1
.role_ok:
    mov dword [rbx + RTC_REMOTE_SET], 1
    mov dword [rbx + RTC_STATE], RTC_ST_CONNECTING
    mov qword [rbx + RTC_LAST_TX_US], 0
    xor eax, eax
    jmp .ret

.fail:
    mov rax, -1
.ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_create_channel(edi=peer_id, rsi=label_ptr, edx=label_len) -> eax = chan_id
; ----------------------------------------------------------------------------
webrtc_create_channel:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax

    test r12, r12
    jz .no_label
    test r13d, r13d
    jz .no_label
    cmp r13d, 63
    jbe .lb_ok
    mov r13d, 63
.lb_ok:
    lea rdi, [rbx + RTC_CHAN_LABEL]
    mov rsi, r12
    mov edx, r13d
    call mem_copy
    mov byte [rbx + RTC_CHAN_LABEL + r13], 0
    mov [rbx + RTC_CHAN_LABEL_LEN], r13d
.no_label:
    mov eax, [rbx + RTC_CHAN_COUNT]
    inc dword [rbx + RTC_CHAN_COUNT]
    jmp .ret
.fail:
    mov rax, -1
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_connect_step(edi=peer_id, esi=timeout_ms) -> eax (1=open, 0=handshaking, -1=err)
; ----------------------------------------------------------------------------
webrtc_connect_step:
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; [0..7] struct pollfd; 3 pushes=24+8=32, +16=48 (16B aligned)

    mov r12d, esi               ; timeout_ms
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax

    cmp dword [rbx + RTC_STATE], RTC_ST_OPEN
    je .is_open
    cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    je .fail
    cmp dword [rbx + RTC_REMOTE_SET], 1
    jne .fail

    ; Compute deadline_us = now_us + timeout_ms * 1000
    call sys_now_us
    movsxd rcx, r12d
    test rcx, rcx
    jns .tm_pos
    xor ecx, ecx
.tm_pos:
    imul rcx, 1000
    lea r13, [rax + rcx]        ; r13 = deadline_us

.step_loop:
    ; 1. Drive TX / retransmits
    mov rdi, rbx
    call rtc_drive_tx

    ; 2. Drain & process all ready UDP packets
    mov rdi, rbx
    call rtc_process_udp_rx
    test eax, eax
    js .fail

    ; 3. Check if DataChannel is now OPEN
    cmp dword [rbx + RTC_STATE], RTC_ST_OPEN
    je .is_open
    cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    je .fail

    ; If RX triggered an immediate TX (LAST_TX_US == 0), loop right away!
    cmp qword [rbx + RTC_LAST_TX_US], 0
    je .step_loop

    ; 4. Check deadline
    call sys_now_us
    cmp rax, r13
    jae .handshaking

    ; Wait up to min(remaining_ms, 20) in poll(fd, POLLIN)
    mov rcx, r13
    sub rcx, rax
    add rcx, 999
    xor edx, edx
    mov rax, rcx
    mov r8d, 1000
    div r8                      ; rax = rem_ms
    cmp rax, 20
    jbe .poll_now
    mov eax, 20
.poll_now:
    mov ecx, [rbx + RTC_FD]
    mov [rsp + 0], ecx
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0
    mov rdi, rsp
    mov esi, 1
    mov edx, eax
    call sys_poll
    jmp .step_loop

.is_open:
    mov eax, 1
    jmp .ret
.handshaking:
    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_send(edi=peer_id, rsi=data_ptr, edx=data_len) -> eax = 0 ok, -1 err
; ----------------------------------------------------------------------------
webrtc_send:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax
    cmp dword [rbx + RTC_STATE], RTC_ST_OPEN
    jne .fail
    test r12, r12
    jz .fail

    mov rdi, rbx
    mov rsi, r12
    mov edx, r13d
    mov ecx, SCTP_PPID_STRING
    call rtc_sctp_send_data
    jmp .ret
.fail:
    mov rax, -1
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_recv(edi=peer_id, rsi=buf_out, edx=buf_cap, ecx=timeout_ms) -> rax = bytes or 0 or -1
; ----------------------------------------------------------------------------
webrtc_recv:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16                 ; [0..7] pollfd; 5 pushes=40+8=48, +16=64 (16B aligned)

    mov r12, rsi                ; buf_out
    mov r13d, edx               ; buf_cap
    mov r14d, ecx               ; timeout_ms
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax

    ; Fast path: message already queued in RX ring
    mov rdi, rbx
    mov rsi, r12
    mov edx, r13d
    call rtc_rxq_pop
    test rax, rax
    jnz .ret

    cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    je .fail

    ; Compute deadline_us
    call sys_now_us
    movsxd rcx, r14d
    test rcx, rcx
    jns .tm_ok
    xor ecx, ecx
.tm_ok:
    imul rcx, 1000
    lea r15, [rax + rcx]        ; deadline_us

.recv_lp:
    mov rdi, rbx
    call rtc_process_udp_rx
    test eax, eax
    js .fail

    mov rdi, rbx
    mov rsi, r12
    mov edx, r13d
    call rtc_rxq_pop
    test rax, rax
    jnz .ret

    call sys_now_us
    cmp rax, r15
    jae .timeout

    mov rcx, r15
    sub rcx, rax
    add rcx, 999
    xor edx, edx
    mov rax, rcx
    mov r8d, 1000
    div r8
    cmp rax, 50
    jbe .do_poll
    mov eax, 50
.do_poll:
    mov ecx, [rbx + RTC_FD]
    mov [rsp + 0], ecx
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0
    mov rdi, rsp
    mov esi, 1
    mov edx, eax
    call sys_poll
    jmp .recv_lp

.timeout:
    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_get_state(edi=peer_id) -> eax (0=new, 1=connecting, 2=open, 3=closed)
; ----------------------------------------------------------------------------
webrtc_get_state:
    cmp edi, RTC_MAX_PEERS
    jae .closed
    mov eax, edi
    shl rax, RTC_PEER_SHIFT
    lea rcx, [rel g_rtc_peers]
    add rax, rcx
    cmp dword [rax + RTC_ACTIVE], 1
    jne .closed
    mov eax, [rax + RTC_STATE]
    ret
.closed:
    mov eax, RTC_ST_CLOSED
    ret

; ----------------------------------------------------------------------------
; webrtc_close(edi=peer_id)
; ----------------------------------------------------------------------------
webrtc_close:
    push rbx
    call rtc_get_peer
    test rax, rax
    jz .done
    mov rbx, rax
    mov edi, [rbx + RTC_FD]
    cmp edi, 0
    jl .mark
    call sys_close
    mov dword [rbx + RTC_FD], -1
.mark:
    mov eax, [rbx + RTC_PEER_ID]
    shl rax, RTC_VID_SHIFT
    lea rdi, [rel g_rtc_vid]
    add rdi, rax
    mov esi, RTC_VID_SIZE
    call mem_zero
    mov dword [rbx + RTC_STATE], RTC_ST_CLOSED
    mov dword [rbx + RTC_ACTIVE], 0
.done:
    pop rbx
    ret

; ============================================================================
; SECTION 7: DTLS-SRTP Exporter (RFC 5705/8446/7714) & RTP/VP8 Video Track
; ============================================================================

; Internal: rtc_get_vid(rdi=peer) -> rax = RtcVideo*
rtc_get_vid:
    mov eax, [rdi + RTC_PEER_ID]
    shl rax, RTC_VID_SHIFT
    lea rcx, [rel g_rtc_vid]
    add rax, rcx
    ret

; Internal: rtc_srtp_kdf(rdi=mkey16, rsi=msalt12, rdx=skey16_out, rcx=ssalt12_out)
; RFC 3711 Section 4.3.1 / RFC 7714 Section 13 SRTP AES-128-GCM session key & salt KDF (r=0).
rtc_srtp_kdf:
    push rbx
    push r12
    push r13
    sub rsp, 32                 ; [0..15] iv16, [16..31] tmp16 (3 pushes+ret=32, +32=64)
    mov rbx, rdi                ; mkey16
    mov r12, rdx                ; skey16_out
    mov r13, rcx                ; ssalt12_out

    ; iv16 = msalt12 || 0x00000000
    mov rax, [rsi + 0]
    mov [rsp + 0], rax
    mov eax, [rsi + 8]
    mov [rsp + 8], eax
    mov dword [rsp + 12], 0

    ; Label 0x00 (SRTP encryption key, 16B): AES-128-ECB(mkey, iv)
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call aes128_ecb_block

    ; Label 0x02 (SRTP salt, 12B): iv[7] ^= 0x02; AES-128-ECB(mkey, iv)[0..11]
    xor byte [rsp + 7], 0x02
    mov rdi, rbx
    mov rsi, rsp
    lea rdx, [rsp + 16]
    call aes128_ecb_block

    mov rax, [rsp + 16]
    mov [r13 + 0], rax
    mov eax, [rsp + 24]
    mov [r13 + 8], eax

    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_dtls_derive_srtp_keys(rdi=peer, rsi=th_sfin32)
; RFC 8446 Section 7.5 + RFC 5764 + RFC 7714 Section 14.2 ("EXTRACTOR-dtls_srtp", 56B).
rtc_dtls_derive_srtp_keys:
    push rbx
    push r12
    push r13
    sub rsp, 128                ; [0..31] exp_master, [32..63] derived_srtp, [64..119] km56
    mov rbx, rdi
    mov r12, rsi                ; th_sfin32

    mov rdi, rbx
    call rtc_get_vid
    mov r13, rax                ; vid

    ; 1. exp_master = HKDF-Expand-Label(master_secret, "exp master", th_sfin32, 32)
    lea rdi, [rbx + RTC_MASTER_SECRET]
    lea rsi, [rel rtc_lbl_exp_master]
    mov edx, 10
    mov rcx, r12
    mov r8d, 32
    mov r9, rsp
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    ; 2. derived_srtp = HKDF-Expand-Label(exp_master, "EXTRACTOR-dtls_srtp", SHA256(""), 32)
    mov rdi, rsp
    lea rsi, [rel rtc_lbl_dtls_srtp]
    mov edx, 19
    lea rcx, [rel rtc_sha256_empty]
    mov r8d, 32
    lea r9, [rsp + 32]
    sub rsp, 16
    mov qword [rsp], 32
    call hkdf_expand_label
    add rsp, 16

    ; 3. km[56] = HKDF-Expand-Label(derived_srtp, "exporter", SHA256(""), 56)
    ;    km[0..15]=c_mkey, km[16..31]=s_mkey, km[32..43]=c_msalt, km[44..55]=s_msalt
    lea rdi, [rsp + 32]
    lea rsi, [rel rtc_lbl_exporter]
    mov edx, 8
    lea rcx, [rel rtc_sha256_empty]
    mov r8d, 32
    lea r9, [rsp + 64]
    sub rsp, 16
    mov qword [rsp], 56
    call hkdf_expand_label
    add rsp, 16

    ; 4. Derive client & server SRTP AES-128-GCM session keys & salts
    lea rdi, [rsp + 64]         ; client master key
    lea rsi, [rsp + 96]         ; client master salt
    lea rdx, [r13 + VID_C_SRTP_KEY]
    lea rcx, [r13 + VID_C_SRTP_SALT]
    call rtc_srtp_kdf

    lea rdi, [rsp + 80]         ; server master key
    lea rsi, [rsp + 108]        ; server master salt
    lea rdx, [r13 + VID_S_SRTP_KEY]
    lea rcx, [r13 + VID_S_SRTP_SALT]
    call rtc_srtp_kdf

    mov dword [r13 + VID_SRTP_ACTIVE], 1

    add rsp, 128
    pop r13
    pop r12
    pop rbx
    ret

; Internal: rtc_srtp_build_iv(rdi=iv12_out, rsi=salt12, edx=ssrc_be, ecx=roc_host, r8d=seq_be16)
; RFC 7714 Section 8.1: IV = (0x0000 || SSRC_BE || ROC_BE || SEQ_BE) XOR salt12
rtc_srtp_build_iv:
    mov rax, [rsi + 0]
    mov [rdi + 0], rax
    mov eax, [rsi + 8]
    mov [rdi + 8], eax
    xor [rdi + 2], edx          ; bytes 2..5 = SSRC (BE)
    mov eax, ecx
    bswap eax
    xor [rdi + 6], eax          ; bytes 6..9 = ROC (BE)
    xor [rdi + 10], r8w         ; bytes 10..11 = SEQ (BE)
    ret

; Internal: rtc_handle_srtp(rdi=peer, rsi=pkt, edx=pkt_len)
; Decrypts & authenticates RFC 7714 SRTP AES-128-GCM packet (fail-closed!),
; parses RFC 7741 VP8 payload descriptor, and reassembles complete VP8 frames.
rtc_handle_srtp:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 2456               ; [0..11] iv12, [16] hdr_len(d), [20] seq_host(d), [24] ts_host(d)
                                ; [28] marker(d), [32] pkt_roc(d), [36] pt_len(d), [48..2447] pt_buf
                                ; 6 pushes+ret=56, +2456=2512 (16B aligned)

    mov rbx, rdi                ; peer
    mov r12, rsi                ; pkt
    mov r13d, edx               ; pkt_len

    mov rdi, rbx
    call rtc_get_vid
    mov r14, rax                ; vid

    cmp dword [r14 + VID_SRTP_ACTIVE], 1
    jne .done
    ; Minimum: 12B RTP hdr + 1B VP8 desc + 16B GCM tag = 29B
    cmp r13d, 29
    jb .auth_fail
    cmp r13d, RTC_IO_MAX
    ja .auth_fail

    ; Check RTP v2 and payload type 96 (VP8)
    movzx eax, byte [r12 + 0]
    mov ecx, eax
    shr ecx, 6
    cmp ecx, 2
    jne .done
    movzx ecx, byte [r12 + 1]
    mov edx, ecx
    shr edx, 7
    mov [rsp + 28], edx         ; marker M
    and ecx, 0x7F
    cmp ecx, RTC_RTP_PT_VP8
    jne .done

    ; Compute RTP header length (12 + 4*CC + optional extension)
    mov ecx, eax
    and ecx, 0x0F
    shl ecx, 2
    add ecx, 12
    test al, 0x10               ; X extension bit?
    jz .hdr_ok
    lea edx, [ecx + 4]
    cmp edx, r13d
    ja .auth_fail
    movzx edx, word [r12 + rcx + 2]
    rol dx, 8
    shl edx, 2
    lea ecx, [ecx + edx + 4]
.hdr_ok:
    lea eax, [ecx + 17]         ; hdr_len + >=1B payload + 16B tag
    cmp eax, r13d
    ja .auth_fail
    mov [rsp + 16], ecx         ; hdr_len

    mov eax, r13d
    sub eax, ecx
    sub eax, 16
    mov [rsp + 36], eax         ; pt_len

    ; Extract SEQ (BE & host), TS (host), SSRC (BE)
    movzx r8d, word [r12 + 2]   ; seq_be16
    mov eax, r8d
    rol ax, 8
    mov [rsp + 20], eax         ; seq_host
    mov edx, [r12 + 4]
    bswap edx
    mov [rsp + 24], edx         ; ts_host
    mov edx, [r12 + 8]          ; ssrc_be

    ; Determine pkt_roc (handle 16-bit sequence wraparound cleanly)
    mov ecx, [r14 + VID_RX_ROC]
    mov ebp, [r14 + VID_RX_MAX_SEQ]
    cmp ebp, 0
    jl .roc_ok
    cmp ebp, 0xF000
    jb .roc_ok
    cmp eax, 0x1000
    jae .roc_ok
    inc ecx                     ; wrapped seq -> roc + 1
.roc_ok:
    mov [rsp + 32], ecx         ; pkt_roc

    ; Select RX SRTP key & salt (client receives server_write; server receives client_write)
    cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    je .rx_srv_keys
    lea r15, [r14 + VID_C_SRTP_KEY]
    lea rsi, [r14 + VID_C_SRTP_SALT]
    jmp .build_iv
.rx_srv_keys:
    lea r15, [r14 + VID_S_SRTP_KEY]
    lea rsi, [r14 + VID_S_SRTP_SALT]
.build_iv:
    mov rdi, rsp                ; iv12_out
    ; rsi=salt12, edx=ssrc_be, ecx=pkt_roc, r8d=seq_be16
    call rtc_srtp_build_iv

    ; Decrypt & authenticate with AES-128-GCM (AAD = RTP header)
    mov ecx, [rsp + 16]         ; hdr_len
    mov r9d, [rsp + 36]         ; ct_len = pt_len
    lea r8, [r12 + rcx]         ; ct
    lea r10, [r8 + r9]          ; tag16_in
    lea rax, [rsp + 48]         ; pt_out
    mov rdi, r15                ; rx_key16
    mov rsi, rsp                ; iv12
    mov rdx, r12                ; aad = RTP header
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call aes128_gcm_decrypt
    add rsp, 16
    test rax, rax
    js .auth_fail

    ; Authentication succeeded!
    inc dword [r14 + VID_SRTP_AUTH_OK]
    inc dword [r14 + VID_RX_PKTS]

    ; Commit ROC & max_seq
    mov eax, [rsp + 32]
    cmp eax, [r14 + VID_RX_ROC]
    jbe .upd_max_seq
    mov [r14 + VID_RX_ROC], eax
    mov eax, [rsp + 20]
    mov [r14 + VID_RX_MAX_SEQ], eax
    jmp .parse_vp8
.upd_max_seq:
    mov eax, [rsp + 20]
    cmp eax, [r14 + VID_RX_MAX_SEQ]
    jle .parse_vp8
    mov [r14 + VID_RX_MAX_SEQ], eax

.parse_vp8:
    ; Parse RFC 7741 VP8 Payload Descriptor at [rsp + 48], len = [rsp + 36]
    lea r15, [rsp + 48]
    mov r13d, [rsp + 36]        ; pt_len
    movzx eax, byte [r15 + 0]   ; desc0
    mov ecx, eax
    shr ecx, 4
    and ecx, 1                  ; s_bit = start of VP8 partition 0
    mov edx, 1                  ; desc_len = 1
    test al, 0x80               ; X extension bit?
    jz .vp8_desc_ok
    cmp edx, r13d
    jae .done
    movzx r8d, byte [r15 + 1]   ; ext byte (I, L, T, K)
    inc edx
    test r8d, 0x80              ; I (PictureID)
    jz .chk_l
    cmp edx, r13d
    jae .done
    test byte [r15 + rdx], 0x80 ; M (15-bit PictureID)
    jz .pid_7
    add edx, 2
    jmp .chk_l
.pid_7:
    inc edx
.chk_l:
    test r8d, 0x40              ; L (TL0PICIDX)
    jz .chk_tk
    inc edx
.chk_tk:
    test r8d, 0x30              ; T or K
    jz .vp8_desc_ok
    inc edx
.vp8_desc_ok:
    cmp edx, r13d
    jae .done
    sub r13d, edx               ; r13d = vp8_payload_len
    add r15, rdx                ; r15 = vp8_payload_ptr

    ; Reassemble VP8 frame into g_rtc_vid_asm[peer_id]
    mov eax, [rbx + RTC_PEER_ID]
    shl rax, RTC_VID_BUF_SHIFT
    lea rbp, [rel g_rtc_vid_asm]
    add rbp, rax                ; asm_buf

    test ecx, ecx
    jz .asm_cont
    ; S=1: start of new VP8 frame
    mov dword [r14 + VID_ASM_ACTIVE], 1
    mov dword [r14 + VID_ASM_LEN], 0
    mov eax, [rsp + 24]
    mov [r14 + VID_ASM_TS], eax
    mov eax, [rsp + 20]
    mov [r14 + VID_ASM_LAST_SEQ], eax
    jmp .asm_copy

.asm_cont:
    cmp dword [r14 + VID_ASM_ACTIVE], 1
    jne .done
    mov eax, [rsp + 24]
    cmp eax, [r14 + VID_ASM_TS]
    jne .asm_abort
    mov eax, [r14 + VID_ASM_LAST_SEQ]
    inc eax
    and eax, 0xFFFF
    cmp eax, [rsp + 20]
    jne .asm_abort
    mov [r14 + VID_ASM_LAST_SEQ], eax

.asm_copy:
    mov eax, [r14 + VID_ASM_LEN]
    lea ecx, [eax + r13d]
    cmp ecx, RTC_VID_FRAME_MAX
    ja .asm_abort
    lea rdi, [rbp + rax]
    mov rsi, r15
    mov edx, r13d
    push rcx
    call mem_copy
    pop rcx
    mov [r14 + VID_ASM_LEN], ecx

    ; Final RTP packet of frame (Marker M=1)?
    cmp dword [rsp + 28], 1
    jne .done

    ; Publish complete frame to g_rtc_vid_rdy[peer_id]
    mov eax, [rbx + RTC_PEER_ID]
    shl rax, RTC_VID_BUF_SHIFT
    lea rdi, [rel g_rtc_vid_rdy]
    add rdi, rax
    mov rsi, rbp
    mov edx, ecx
    push rcx
    call mem_copy
    pop rcx
    mov [r14 + VID_READY_LEN], ecx
    mov [r14 + VID_LAST_VP8_BYTES], ecx
    mov dword [r14 + VID_HAS_READY], 1
    mov dword [r14 + VID_ASM_ACTIVE], 0
    jmp .done

.asm_abort:
    mov dword [r14 + VID_ASM_ACTIVE], 0
    jmp .done

.auth_fail:
    inc dword [r14 + VID_SRTP_AUTH_FAIL]
    mov dword [r14 + VID_LAST_AUTH_ERR], 1

.done:
    add rsp, 2456
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; ============================================================================
; PUBLIC VIDEO / SRTP API EXPORTS
; ============================================================================

; ----------------------------------------------------------------------------
; webrtc_enable_video(edi=peer_id, esi=w, edx=h) -> eax (0 ok, -1 err)
; ----------------------------------------------------------------------------
webrtc_enable_video:
    push rbx
    push r12
    push r13
    sub rsp, 16
    mov r12d, esi               ; w
    mov r13d, edx               ; h
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax
    cmp r12d, 1
    jl .fail
    cmp r13d, 1
    jl .fail
    cmp r12d, 4096
    jg .fail
    cmp r13d, 4096
    jg .fail

    mov dword [rbx + RTC_VIDEO_EN], 1
    mov rdi, rbx
    call rtc_get_vid
    mov rdi, rax
    mov dword [rdi + VID_ENABLED], 1
    mov [rdi + VID_WIDTH], r12d
    mov [rdi + VID_HEIGHT], r13d

    ; Initialize random SSRC, starting SEQ=1, TS=90000
    cmp dword [rdi + VID_TX_SSRC], 0
    jne .ssrc_ok
    push rdi
    lea rdi, [rdi + VID_TX_SSRC]
    mov esi, 4
    xor edx, edx
    call sys_getrandom
    pop rdi
    or  dword [rdi + VID_TX_SSRC], 1
    mov dword [rdi + VID_TX_SEQ], 1
    mov dword [rdi + VID_TX_TS], 90000
.ssrc_ok:
    xor eax, eax
    jmp .ret
.fail:
    mov eax, -1
.ret:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_send_video_frame(edi=peer_id, rsi=bgra_pixels, edx=w, ecx=h) -> eax (bytes sent > 0, or <= 0 err)
; Encodes BGRA frame via vp8_encode_keyframe, chunks into RFC 7741 VP8/RTP packets,
; encrypts & authenticates each packet with RFC 7714 SRTP AES-128-GCM, and sends via UDP.
; ----------------------------------------------------------------------------
webrtc_send_video_frame:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1256               ; [0..11] iv12, [16] vp8_len(d), [20] offset(d), [24] total_sent(d)
                                ; [28] chunk_len(d), [32] w(d), [36] h(d), [48..1247] pt_buf (1200B)
                                ; 6 pushes+ret=56, +1256=1312 (16B aligned)

    mov r12, rsi                ; bgra_pixels
    mov [rsp + 32], edx         ; w
    mov [rsp + 36], ecx         ; h
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax                ; peer

    test r12, r12
    jz .fail
    cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    je .fail

    mov rdi, rbx
    call rtc_get_vid
    mov r13, rax                ; vid
    cmp dword [r13 + VID_SRTP_ACTIVE], 1
    jne .fail

    ; Ensure TX SSRC is initialized even if caller didn't explicitly call webrtc_enable_video
    cmp dword [r13 + VID_TX_SSRC], 0
    jne .enc_frame
    lea rdi, [r13 + VID_TX_SSRC]
    mov esi, 4
    xor edx, edx
    call sys_getrandom
    or  dword [r13 + VID_TX_SSRC], 1
    mov dword [r13 + VID_TX_SEQ], 1
    mov dword [r13 + VID_TX_TS], 90000

.enc_frame:
    ; 1. Encode BGRA frame into RFC 6386 VP8 keyframe in g_rtc_vid_tx
    mov rdi, r12
    mov esi, [rsp + 32]
    mov edx, [rsp + 36]
    lea rcx, [rel g_rtc_vid_tx]
    mov r8d, RTC_VID_FRAME_MAX
    call vp8_encode_keyframe
    test rax, rax
    jle .fail
    mov [rsp + 16], eax         ; vp8_len
    mov [r13 + VID_LAST_VP8_BYTES], eax

    ; Advance 90 kHz timestamp by 3000 ticks (30 fps)
    add dword [r13 + VID_TX_TS], 3000
    mov dword [rsp + 20], 0     ; offset = 0
    mov dword [rsp + 24], 0     ; total_sent = 0

    ; Select TX SRTP key (r14) & salt (r15)
    cmp dword [rbx + RTC_IS_DTLS_CLIENT], 1
    je .tx_cli_keys
    lea r14, [r13 + VID_S_SRTP_KEY]
    lea r15, [r13 + VID_S_SRTP_SALT]
    jmp .pkt_loop
.tx_cli_keys:
    lea r14, [r13 + VID_C_SRTP_KEY]
    lea r15, [r13 + VID_C_SRTP_SALT]

.pkt_loop:
    mov eax, [rsp + 16]         ; vp8_len
    sub eax, [rsp + 20]         ; rem
    jle .sent_all
    mov ecx, RTC_RTP_MTU_CHUNK
    cmp eax, ecx
    jbe .chunk_ok
    mov eax, ecx
.chunk_ok:
    mov [rsp + 28], eax         ; chunk_len

    ; Build 12-byte RTP header in RTC_TX_BUF (rbp)
    lea rbp, [rbx + RTC_TX_BUF]
    mov byte [rbp + 0], 0x80    ; V=2, P=0, X=0, CC=0
    mov dl, RTC_RTP_PT_VP8      ; PT=96 (VP8)
    mov ecx, [rsp + 20]
    add ecx, eax
    cmp ecx, [rsp + 16]         ; final packet of frame?
    jb .not_last
    or  dl, 0x80                ; RTP Marker M=1
.not_last:
    mov [rbp + 1], dl

    mov eax, [r13 + VID_TX_SEQ]
    mov ecx, eax
    rol cx, 8
    mov [rbp + 2], cx           ; SEQ (BE)

    mov eax, [r13 + VID_TX_TS]
    bswap eax
    mov [rbp + 4], eax          ; TS (BE)

    mov eax, [r13 + VID_TX_SSRC]
    bswap eax
    mov [rbp + 8], eax          ; SSRC (BE)

    ; Build plaintext [1B RFC 7741 VP8 descriptor][chunk_bytes] at [rsp + 48]
    mov byte [rsp + 48], 0x00   ; continuation packet (S=0, PID=0)
    cmp dword [rsp + 20], 0
    jne .desc_ok
    mov byte [rsp + 48], 0x10   ; start of VP8 partition 0 (S=1, PID=0)
.desc_ok:
    lea rdi, [rsp + 49]
    lea rsi, [rel g_rtc_vid_tx]
    mov eax, [rsp + 20]
    add rsi, rax
    mov edx, [rsp + 28]
    call mem_copy

    ; Build 12-byte RFC 7714 SRTP IV
    mov rdi, rsp                ; iv12_out
    mov rsi, r15                ; tx_salt12
    mov edx, [rbp + 8]          ; ssrc_be
    mov ecx, [r13 + VID_TX_ROC] ; tx_roc
    movzx r8d, word [rbp + 2]   ; seq_be16
    call rtc_srtp_build_iv

    ; AES-128-GCM encrypt payload with 12B RTP header as AAD
    mov r9d, [rsp + 28]
    inc r9d                     ; pt_len = 1 + chunk_len
    lea rax, [rbp + 12]         ; ct_out
    lea r10, [rbp + 12 + r9]    ; tag16_out
    mov rdi, r14                ; tx_key16
    mov rsi, rsp                ; iv12
    mov rdx, rbp                ; aad = 12B RTP header
    mov ecx, 12
    lea r8, [rsp + 48]          ; pt
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r10
    call aes128_gcm_encrypt
    add rsp, 16

    ; Send wire SRTP packet: 12 + (1 + chunk_len) + 16 bytes
    mov edx, [rsp + 28]
    add edx, 29
    push rdx
    mov edi, [rbx + RTC_FD]
    mov rsi, rbp
    xor ecx, ecx
    lea r8, [rbx + RTC_REMOTE_SA]
    mov r9d, 16
    call sys_sendto
    pop rdx
    test rax, rax
    js .fail

    add [rsp + 24], edx         ; total_sent += wire_len
    inc dword [r13 + VID_TX_PKTS]

    ; Increment 16-bit RTP sequence number (and ROC on wrap)
    mov eax, [r13 + VID_TX_SEQ]
    inc eax
    and eax, 0xFFFF
    mov [r13 + VID_TX_SEQ], eax
    jnz .no_roc_wrap
    inc dword [r13 + VID_TX_ROC]
.no_roc_wrap:
    mov eax, [rsp + 28]
    add [rsp + 20], eax
    jmp .pkt_loop

.sent_all:
    inc dword [r13 + VID_TX_FRAMES]
    mov eax, [rsp + 24]
    jmp .ret

.fail:
    mov eax, -1
.ret:
    add rsp, 1256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_recv_video_frame(edi=peer_id, rsi=out_img_asset_ptr) -> eax
; Returns: 1 if complete new frame decrypted & decoded into out_img_asset_ptr,
;          0 if no complete frame yet, -1 on SRTP auth failure / error.
; ----------------------------------------------------------------------------
webrtc_recv_video_frame:
    push rbx
    push r12
    push r13
    mov r12, rsi                ; out_img_asset_ptr
    call rtc_get_peer
    test rax, rax
    jz .fail
    mov rbx, rax

    test r12, r12
    jz .fail
    cmp dword [rbx + RTC_STATE], RTC_ST_CLOSED
    je .fail

    mov rdi, rbx
    call rtc_get_vid
    mov r13, rax                ; vid
    cmp dword [r13 + VID_SRTP_ACTIVE], 1
    jne .fail

    ; Drain UDP packets if no completed frame is buffered yet
    cmp dword [r13 + VID_HAS_READY], 0
    jne .have_frame
    mov rdi, rbx
    call rtc_process_udp_rx
    test eax, eax
    js .fail

    ; Fail-closed on SRTP authentication failure!
    cmp dword [r13 + VID_LAST_AUTH_ERR], 0
    je .chk_ready
    mov dword [r13 + VID_LAST_AUTH_ERR], 0
    jmp .fail

.chk_ready:
    cmp dword [r13 + VID_HAS_READY], 0
    je .none_yet

.have_frame:
    mov dword [r13 + VID_HAS_READY], 0
    mov eax, [rbx + RTC_PEER_ID]
    shl rax, RTC_VID_BUF_SHIFT
    lea rdi, [rel g_rtc_vid_rdy]
    add rdi, rax
    mov esi, [r13 + VID_READY_LEN]
    mov rdx, r12
    call vp8_decode_frame
    test rax, rax
    js .fail

    inc dword [r13 + VID_RX_FRAMES]
    mov eax, 1
    jmp .ret

.none_yet:
    xor eax, eax
    jmp .ret

.fail:
    mov eax, -1
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; webrtc_get_srtp_stats(edi=peer_id, rsi=out_stats_32b) -> eax (0 ok, -1 err)
; [0]=tx_frames, [4]=rx_frames, [8]=tx_pkts, [12]=rx_pkts,
; [16]=srtp_auth_ok, [20]=srtp_auth_fail, [24]=last_vp8_bytes, [28]=srtp_active
; ----------------------------------------------------------------------------
webrtc_get_srtp_stats:
    test rsi, rsi
    jz .fail
    push rsi
    call rtc_get_peer
    pop rsi
    test rax, rax
    jz .fail
    mov ecx, [rax + RTC_PEER_ID]
    shl rcx, RTC_VID_SHIFT
    lea rdx, [rel g_rtc_vid]
    add rdx, rcx

    mov eax, [rdx + VID_TX_FRAMES]
    mov [rsi + 0], eax
    mov eax, [rdx + VID_RX_FRAMES]
    mov [rsi + 4], eax
    mov eax, [rdx + VID_TX_PKTS]
    mov [rsi + 8], eax
    mov eax, [rdx + VID_RX_PKTS]
    mov [rsi + 12], eax
    mov eax, [rdx + VID_SRTP_AUTH_OK]
    mov [rsi + 16], eax
    mov eax, [rdx + VID_SRTP_AUTH_FAIL]
    mov [rsi + 20], eax
    mov eax, [rdx + VID_LAST_VP8_BYTES]
    mov [rsi + 24], eax
    mov eax, [rdx + VID_SRTP_ACTIVE]
    mov [rsi + 28], eax
    xor eax, eax
    ret
.fail:
    mov eax, -1
    ret
