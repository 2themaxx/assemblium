; src/net/quic.asm - Pure x86-64 Assembly QUIC v1 (RFC 9000 / RFC 9001) + AES-128-GCM
; Implements:
;   - Hardware AES-NI + PCLMULQDQ AES-128-GCM with compact software fallback
;   - QUIC v1 Variable-Length Integers, Initial/Handshake/1-RTT Key Derivation
;   - Header Protection (AES-128-ECB & ChaCha20), Packet Protection (AES-128-GCM & ChaCha20-Poly1305)
;   - Coalesced UDP datagram RX, out-of-order CRYPTO & STREAM reassembly, ACKs, Retry, flow control
;   - Embedded TLS 1.3 handshake with fail-closed X.509 chain & CertificateVerify verification
; Zero libc, zero external libraries. System V AMD64 ABI.

%include "syscall.inc"
%include "abi.inc"

extern sys_socket, sys_connect, sys_sendto, sys_recvfrom, sys_poll, sys_close
extern sys_getrandom, sys_now_us
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_len
extern sha256_init, sha256_update, sha256_final, sha256_oneshot
extern hmac_sha256, hkdf_extract, hkdf_expand_label
extern x25519_base, x25519_scalarmult
extern chacha20_block, aead_chacha20_poly1305_encrypt, aead_chacha20_poly1305_decrypt
extern g_tls_insecure, x509_verify_chain, x509_verify_tls_cert_verify
extern mlkem768_keygen, mlkem768_decaps

; ============================================================================
; Constants & QuicConn Layout (96 KB page block)
; ============================================================================
%define QUIC_ALLOC_SIZE         98304
%define QUIC_S0_INIT_CAP        (256 * 1024)
%define QUIC_S0_MAX_CAP         (4 * 1024 * 1024)
%define QUIC_MAX_UDP_PAYLOAD    1200
%define QUIC_INIT_MAX_DATA      (4 * 1024 * 1024)
%define QUIC_MSG_DONTWAIT       0x40

; KeySet struct (80 bytes)
%define KS_KEY                  0       ; byte[32]
%define KS_IV                   32      ; byte[12]
%define KS_HP                   44      ; byte[32]
%define KS_VALID                76      ; dword
%define KS_SIZE                 80

; PnSpace struct (32 bytes)
%define PN_TX_NEXT              0       ; qword
%define PN_RX_LARGEST           8       ; qword (signed, -1 = none)
%define PN_RX_MASK              16      ; qword (64-packet bitmap)
%define PN_ACK_NEEDED           24      ; dword
%define PN_SIZE                 32

; Stream Reassembler struct (288 bytes)
%define RS_BUF_PTR              0       ; qword
%define RS_BUF_CAP              8       ; qword
%define RS_READ_POS             16      ; qword
%define RS_CONTIG_END           24      ; qword
%define RS_FIN_OFF              32      ; qword (-1 if no FIN)
%define RS_SEG_CNT              40      ; dword (max 30)
%define RS_GROWABLE             44      ; dword (1 for stream 0)
%define RS_SEGS                 48      ; 30 * (dword start, dword end) = 240B
%define RS_MAX_SEGS             30
%define RS_SIZE                 288

; QuicConn offsets
%define QC_FD                   0       ; dword
%define QC_STATE                4       ; dword: 0=init, 1=hs, 2=est, 3=closed
%define QC_CIPHER               8       ; dword: 0=AES-128-GCM, 1=ChaCha20
%define QC_INSECURE             12      ; dword
%define QC_CERT_VERIFIED        16      ; dword
%define QC_HS_US                20      ; dword
%define QC_PEER_CLOSED          24      ; dword
%define QC_HS_DONE              28      ; dword
%define QC_GOT_SCID             32      ; dword
%define QC_RETRY_DONE           36      ; dword
%define QC_DCID_LEN             40      ; dword
%define QC_SCID_LEN             44      ; dword
%define QC_DCID                 48      ; byte[20]
%define QC_SCID                 68      ; byte[20]
%define QC_RETRY_TOK_LEN        88      ; dword
%define QC_HOST_LEN             92      ; dword
%define QC_RETRY_TOK            96      ; byte[256]
%define QC_HOST                 352     ; byte[256]

%define QC_C_INIT               608     ; KeySet (80)
%define QC_S_INIT               688     ; KeySet (80)
%define QC_C_HS                 768     ; KeySet (80)
%define QC_S_HS                 848     ; KeySet (80)
%define QC_C_APP                928     ; KeySet (80)
%define QC_S_APP                1008    ; KeySet (80)

%define QC_PN_INIT              1088    ; PnSpace (32)
%define QC_PN_HS                1120    ; PnSpace (32)
%define QC_PN_APP               1152    ; PnSpace (32)

%define QC_CLIENT_PRIV          1184    ; byte[32]
%define QC_CLIENT_PUB           1216    ; byte[32]
%define QC_HS_SECRET            1248    ; byte[32]
%define QC_C_HS_SECRET          1280    ; byte[32]
%define QC_S_HS_SECRET          1312    ; byte[32]
%define QC_MASTER_SECRET        1344    ; byte[32]
%define QC_TRANSCRIPT           1376    ; byte[112]
%define QC_TH_BEFORE_CV         1488    ; byte[32]
%define QC_TH_BEFORE_FIN        1520    ; byte[32]

%define QC_S0_TX_OFF            1552    ; qword
%define QC_S2_TX_OFF            1560    ; qword
%define QC_RX_STREAM_BYTES      1568    ; qword
%define QC_MAX_DATA_SENT        1576    ; qword
%define QC_PATH_CHAL_PEND       1584    ; dword
%define QC_S0_FIN_SENT          1588    ; dword
%define QC_PATH_CHAL_DATA       1592    ; byte[8]
%define QC_CH_LEN               1600    ; dword
%define QC_CFIN_SENT            1604    ; dword
%define QC_CFIN_MSG             1608    ; byte[36]
%define QC_S0_SAVED_LEN         1644    ; dword
%define QC_HS_FLAGS             1648    ; dword: bit0=SH, bit1=EE, bit2=Cert, bit3=CV, bit4=SFin, bit5=Err
%define QC_CERT_OFF             1652    ; dword (offset inside HS crypto buf)
%define QC_CERT_LEN             1656    ; dword
%define QC_CV_OFF               1660    ; dword
%define QC_CV_LEN               1664    ; dword
%define QC_HS_PARSE_POS         1668    ; dword
%define QC_S0_RESET             1672    ; dword
%define QC_GOT_1RTT_DATA        1676    ; dword
%define QC_HS_T0                1680    ; qword

%define QC_REASM_INIT           1696    ; Reasm (288)
%define QC_REASM_HS             1984    ; Reasm (288)
%define QC_REASM_S0             2272    ; Reasm (288)
%define QC_CERT_PTRS            2560    ; qword[8] (64)
%define QC_CERT_LENS            2624    ; dword[8] (32)
%define QC_LAST_TX_US           2656    ; qword
%define QC_S0_RETX_CNT          2664    ; dword
%define QC_USED_PQ              2668    ; dword (1 if X25519MLKEM768 negotiated)

; Embedded buffers inside the 96 KB QuicConn allocation
%define QC_INIT_CRYPTO_BUF      4096    ; 4 KB
%define QC_INIT_CRYPTO_CAP      4096
%define QC_HS_CRYPTO_BUF        8192    ; 32 KB
%define QC_HS_CRYPTO_CAP        32768
%define QC_RX_PKT_BUF           40960   ; 4 KB
%define QC_TX_PKT_BUF           45056   ; 4 KB
%define QC_CH_BUF               49152   ; 4 KB
%define QC_S0_SAVED_BUF         53248   ; 4 KB
%define QC_SCRATCH_BUF          57344   ; 8 KB
%define QC_MLKEM_DK             65536   ; 2400 bytes
%define QC_MLKEM_EK             68096   ; 1184 bytes

; Handshake flag bits
%define QHS_SH                  0x01
%define QHS_EE                  0x02
%define QHS_CERT                0x04
%define QHS_CV                  0x08
%define QHS_SFIN                0x10
%define QHS_ERR                 0x20

; ============================================================================
; Read-only data
; ============================================================================
section .rodata

align 16
gcm_bswap_mask:
    db 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0

; AES-128 S-box (for software fallback if CPU lacks AES-NI)
aes_sbox:
    db 0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76
    db 0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0
    db 0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15
    db 0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75
    db 0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84
    db 0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf
    db 0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8
    db 0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2
    db 0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73
    db 0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb
    db 0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79
    db 0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08
    db 0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a
    db 0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e
    db 0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf
    db 0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16

aes_rcon:
    db 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36

; RFC 9001 v1 Initial Salt (20 bytes)
quic_v1_salt:
    db 0x38, 0x76, 0x2c, 0xf7, 0xf5, 0x59, 0x34, 0xb3, 0x4d, 0x17
    db 0x9a, 0xe6, 0xa4, 0xc8, 0x0c, 0xad, 0xcc, 0xbb, 0x7f, 0x0a

; SHA-256("")
q_sha256_empty:
    db 0xe3, 0xb0, 0xc4, 0x42, 0x98, 0xfc, 0x1c, 0x14
    db 0x9a, 0xfb, 0xf4, 0xc8, 0x99, 0x6f, 0xb9, 0x24
    db 0x27, 0xae, 0x41, 0xe4, 0x64, 0x9b, 0x93, 0x4c
    db 0xa4, 0x95, 0x99, 0x1b, 0x78, 0x52, 0xb8, 0x55

q_zero32:
    times 32 db 0

q_hrr_random:
    db 0xcf, 0x21, 0xad, 0x74, 0xe5, 0x9a, 0x61, 0x11
    db 0xbe, 0x1d, 0x8c, 0x02, 0x1e, 0x65, 0xb8, 0x91
    db 0xc2, 0xa2, 0x11, 0x16, 0x7a, 0xbb, 0x8c, 0x5e
    db 0x07, 0x9e, 0x09, 0xe2, 0xc8, 0xa8, 0x33, 0x9c

; HKDF labels
q_lbl_client_in:    db "client in"
q_lbl_server_in:    db "server in"
q_lbl_quic_key:     db "quic key"
q_lbl_quic_iv:      db "quic iv"
q_lbl_quic_hp:      db "quic hp"
q_lbl_derived:      db "derived"
q_lbl_c_hs:         db "c hs traffic"
q_lbl_s_hs:         db "s hs traffic"
q_lbl_c_ap:         db "c ap traffic"
q_lbl_s_ap:         db "s ap traffic"
q_lbl_finished:     db "finished"

; Static TLS 1.3 ClientHello extensions for QUIC/h3
q_ch_ext_static:
    ; supported_versions (0x002b): TLS 1.3 (0x0304)
    db 0x00, 0x2b, 0x00, 0x03, 0x02, 0x03, 0x04
    ; supported_groups (0x000a): X25519MLKEM768 (0x11ec), x25519 (0x001d)
    db 0x00, 0x0a, 0x00, 0x06, 0x00, 0x04, 0x11, 0xec, 0x00, 0x1d
    ; signature_algorithms (0x000d): 6 verified schemes
    db 0x00, 0x0d, 0x00, 0x0e, 0x00, 0x0c
    db 0x04, 0x03               ; ecdsa_secp256r1_sha256
    db 0x05, 0x03               ; ecdsa_secp384r1_sha384
    db 0x08, 0x04               ; rsa_pss_rsae_sha256
    db 0x08, 0x05               ; rsa_pss_rsae_sha384
    db 0x04, 0x01               ; rsa_pkcs1_sha256
    db 0x05, 0x01               ; rsa_pkcs1_sha384
    ; ALPN (0x0010): ["h3"]
    db 0x00, 0x10, 0x00, 0x05, 0x00, 0x03, 0x02, 'h', '3'
Q_CH_EXT_STATIC_LEN equ $ - q_ch_ext_static

; Fixed prefix of quic_transport_parameters (ext 0x0039) body:
;   0x01 max_idle_timeout                = 30000    (varint 0x80007530, len 4)
;   0x03 max_udp_payload_size            = 1472     (varint 0x45c0, len 2)
;   0x04 initial_max_data                = 4194304  (varint 0x80400000, len 4)
;   0x05 initial_max_stream_data_bidi_l  = 4194304  (varint 0x80400000, len 4)
;   0x06 initial_max_stream_data_bidi_r  = 4194304  (varint 0x80400000, len 4)
;   0x07 initial_max_stream_data_uni     = 1048576  (varint 0x80100000, len 4)
;   0x08 initial_max_streams_bidi        = 16       (varint 0x10, len 1)
;   0x09 initial_max_streams_uni         = 16       (varint 0x10, len 1)
;   Followed dynamically by 0x0f initial_source_connection_id (len 8 + 8 bytes scid)
q_tp_static:
    db 0x01, 0x04, 0x80, 0x00, 0x75, 0x30
    db 0x03, 0x02, 0x45, 0xc0
    db 0x04, 0x04, 0x80, 0x40, 0x00, 0x00
    db 0x05, 0x04, 0x80, 0x40, 0x00, 0x00
    db 0x06, 0x04, 0x80, 0x40, 0x00, 0x00
    db 0x07, 0x04, 0x80, 0x10, 0x00, 0x00
    db 0x08, 0x01, 0x10
    db 0x09, 0x01, 0x10
Q_TP_STATIC_LEN equ $ - q_tp_static

section .bss
align 4
g_aes_hw_checked:   resd 1
g_aes_hw_avail:     resd 1
g_quic_no_h3_ips:   resd 16
g_quic_no_h3_idx:   resd 1

section .text

; Public exports
global aes128_ecb_block, aes128_gcm_encrypt, aes128_gcm_decrypt
global quic_derive_initial_secrets
global quic_varint_encode, quic_varint_decode, quic_parse_frames
global quic_connect, quic_stream_send, quic_stream_recv
global quic_is_cert_verified, quic_is_pq, quic_get_hs_us, quic_close

; ============================================================================
; SECTION 1: AES-128 & AES-128-GCM (Hardware AES-NI + PCLMULQDQ + SW Fallback)
; ============================================================================

; Internal: aes_check_hw() -> eax = 1 if AES-NI + PCLMULQDQ present, 0 otherwise
aes_check_hw:
    cmp dword [rel g_aes_hw_checked], 0
    jne .cached
    push rbx
    mov eax, 1
    cpuid
    xor eax, eax
    test ecx, (1 << 25)         ; AES-NI
    jz .store
    test ecx, (1 << 1)          ; PCLMULQDQ
    jz .store
    mov eax, 1
.store:
    mov [rel g_aes_hw_avail], eax
    mov dword [rel g_aes_hw_checked], 1
    pop rbx
    ret
.cached:
    mov eax, [rel g_aes_hw_avail]
    ret

; Internal: aes128_expand_ni(rdi=key16, rsi=rk176_aligned16)
aes128_expand_ni:
    movdqu xmm0, [rdi]
    movdqa [rsi + 0], xmm0
    aeskeygenassist xmm1, xmm0, 0x01
    call .step
    movdqa [rsi + 16], xmm0
    aeskeygenassist xmm1, xmm0, 0x02
    call .step
    movdqa [rsi + 32], xmm0
    aeskeygenassist xmm1, xmm0, 0x04
    call .step
    movdqa [rsi + 48], xmm0
    aeskeygenassist xmm1, xmm0, 0x08
    call .step
    movdqa [rsi + 64], xmm0
    aeskeygenassist xmm1, xmm0, 0x10
    call .step
    movdqa [rsi + 80], xmm0
    aeskeygenassist xmm1, xmm0, 0x20
    call .step
    movdqa [rsi + 96], xmm0
    aeskeygenassist xmm1, xmm0, 0x40
    call .step
    movdqa [rsi + 112], xmm0
    aeskeygenassist xmm1, xmm0, 0x80
    call .step
    movdqa [rsi + 128], xmm0
    aeskeygenassist xmm1, xmm0, 0x1b
    call .step
    movdqa [rsi + 144], xmm0
    aeskeygenassist xmm1, xmm0, 0x36
    call .step
    movdqa [rsi + 160], xmm0
    ret
.step:
    pshufd xmm1, xmm1, 0xFF
    movdqa xmm2, xmm0
    pslldq xmm2, 4
    pxor   xmm0, xmm2
    pslldq xmm2, 4
    pxor   xmm0, xmm2
    pslldq xmm2, 4
    pxor   xmm0, xmm2
    pxor   xmm0, xmm1
    ret

; Internal: aes128_enc_xmm0_ni(rdi=rk176_aligned16, xmm0=block) -> xmm0=encrypted
aes128_enc_xmm0_ni:
    pxor       xmm0, [rdi + 0]
    aesenc     xmm0, [rdi + 16]
    aesenc     xmm0, [rdi + 32]
    aesenc     xmm0, [rdi + 48]
    aesenc     xmm0, [rdi + 64]
    aesenc     xmm0, [rdi + 80]
    aesenc     xmm0, [rdi + 96]
    aesenc     xmm0, [rdi + 112]
    aesenc     xmm0, [rdi + 128]
    aesenc     xmm0, [rdi + 144]
    aesenclast xmm0, [rdi + 160]
    ret

; Internal: ghash_mul_pclmul(xmm0=X_ref, xmm1=H_ref) -> xmm0 = (X * H) in reflected bit order
; Clobbers xmm2..xmm9. Both inputs and output are byte-swapped (bswap128) form.
ghash_mul_pclmul:
    ; Karatsuba / schoolbook 128x128 -> 256-bit carry-less multiply: (xmm6 : xmm3)
    movdqa    xmm3, xmm0
    pclmulqdq xmm3, xmm1, 0x00  ; lo = X0 * H0
    movdqa    xmm6, xmm0
    pclmulqdq xmm6, xmm1, 0x11  ; hi = X1 * H1
    movdqa    xmm4, xmm0
    pclmulqdq xmm4, xmm1, 0x10  ; m1 = X0 * H1
    movdqa    xmm5, xmm0
    pclmulqdq xmm5, xmm1, 0x01  ; m2 = X1 * H0
    pxor      xmm4, xmm5        ; mid = m1 ^ m2
    movdqa    xmm5, xmm4
    pslldq    xmm4, 8
    psrldq    xmm5, 8
    pxor      xmm3, xmm4        ; xmm3 = full low 128
    pxor      xmm6, xmm5        ; xmm6 = full high 128

    ; Shift 256-bit product (xmm6 : xmm3) left by 1 bit for reflected GF(2^128) alignment
    movdqa    xmm7, xmm6
    psllq     xmm6, 1
    psrlq     xmm7, 63
    pslldq    xmm7, 8
    por       xmm6, xmm7

    movdqa    xmm7, xmm3
    psrlq     xmm7, 63
    movdqa    xmm8, xmm7
    psrldq    xmm8, 8
    por       xmm6, xmm8

    psllq     xmm3, 1
    pslldq    xmm7, 8
    por       xmm3, xmm7

    ; Phase 1: reduce bits 0..6 of L0 into L1 using P(t) = t^128 + t^7 + t^2 + t + 1
    movdqa    xmm7, xmm3
    movdqa    xmm8, xmm3
    movdqa    xmm9, xmm3
    psllq     xmm7, 63
    psllq     xmm8, 62
    psllq     xmm9, 57
    pxor      xmm7, xmm8
    pxor      xmm7, xmm9
    pslldq    xmm7, 8
    pxor      xmm3, xmm7        ; xmm3 = Q_lo'

    ; Phase 2: fold Q_lo' ^ (Q_lo' >> 1) ^ (Q_lo' >> 2) ^ (Q_lo' >> 7) into xmm6
    movdqa    xmm7, xmm3
    psrldq    xmm7, 8           ; [0 : L1']
    pxor      xmm6, xmm3

    movdqa    xmm8, xmm3
    psrlq     xmm8, 1
    movdqa    xmm9, xmm7
    psllq     xmm9, 63
    pxor      xmm8, xmm9
    pxor      xmm6, xmm8

    movdqa    xmm8, xmm3
    psrlq     xmm8, 2
    movdqa    xmm9, xmm7
    psllq     xmm9, 62
    pxor      xmm8, xmm9
    pxor      xmm6, xmm8

    movdqa    xmm8, xmm3
    psrlq     xmm8, 7
    movdqa    xmm9, xmm7
    psllq     xmm9, 57
    pxor      xmm8, xmm9
    pxor      xmm6, xmm8

    movdqa    xmm0, xmm6
    ret

; ---- Compact Software AES-128 & GHASH Fallback (if CPU lacks AES-NI/PCLMULQDQ) ----

; Internal: aes128_expand_sw(rdi=key16, rsi=rk176)
aes128_expand_sw:
    push rbx
    push r12
    mov rax, [rdi]
    mov [rsi], rax
    mov rax, [rdi + 8]
    mov [rsi + 8], rax
    lea r8, [rel aes_sbox]
    lea r9, [rel aes_rcon]
    xor ecx, ecx                ; round 0..9
    lea r10, [rsi + 16]         ; dst round key
.rloop:
    movzx eax, byte [r10 - 3]   ; rotword + subword + rcon
    movzx eax, byte [r8 + rax]
    xor al, [r9 + rcx]
    xor al, [r10 - 16]
    mov [r10 + 0], al
    movzx eax, byte [r10 - 2]
    movzx eax, byte [r8 + rax]
    xor al, [r10 - 15]
    mov [r10 + 1], al
    movzx eax, byte [r10 - 1]
    movzx eax, byte [r8 + rax]
    xor al, [r10 - 14]
    mov [r10 + 2], al
    movzx eax, byte [r10 - 4]
    movzx eax, byte [r8 + rax]
    xor al, [r10 - 13]
    mov [r10 + 3], al
    mov edx, 4
.wloop:
    mov eax, [r10 + rdx - 4]
    xor eax, [r10 + rdx - 16]
    mov [r10 + rdx], eax
    add edx, 4
    cmp edx, 16
    jb .wloop
    add r10, 16
    inc ecx
    cmp ecx, 10
    jb .rloop
    pop r12
    pop rbx
    ret

; Internal: gf_xtime(al) -> al = (al << 1) ^ ((al & 0x80) ? 0x1b : 0)
aes_xtime:
    movzx edx, al
    shl al, 1
    test dl, 0x80
    jz .done
    xor al, 0x1b
.done:
    ret

; Internal: aes128_enc_block_sw(rdi=rk176, rsi=in16, rdx=out16)
aes128_enc_block_sw:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 40                 ; [0..15] st, [16..31] tmp, [32] out16
    mov [rsp + 32], rdx
    mov r12, rdi                ; rk
    lea r13, [rel aes_sbox]

    ; Initial AddRoundKey
    mov rax, [rsi]
    xor rax, [r12]
    mov [rsp], rax
    mov rax, [rsi + 8]
    xor rax, [r12 + 8]
    mov [rsp + 8], rax

    mov r14d, 1                 ; round 1..10
.round:
    ; SubBytes + ShiftRows into tmp[0..15]
    ; Col 0: (0,5,10,15), Col 1: (4,9,14,3), Col 2: (8,13,2,7), Col 3: (12,1,6,11)
    xor ecx, ecx
.sr:
    ; col c = ecx/4, row r = ecx%4 -> src idx = ((c + r) & 3)*4 + r
    mov eax, ecx
    shr eax, 2                  ; c
    mov edx, ecx
    and edx, 3                  ; r
    add eax, edx
    and eax, 3
    shl eax, 2
    add eax, edx
    movzx ebx, byte [rsp + rax]
    mov bl, [r13 + rbx]
    mov [rsp + 16 + rcx], bl
    inc ecx
    cmp ecx, 16
    jb .sr

    cmp r14d, 10
    je .last_ark

    ; MixColumns: tmp -> st
    xor ecx, ecx                ; col offset 0,4,8,12
.mc:
    mov r8b,  [rsp + 16 + rcx + 0]
    mov r9b,  [rsp + 16 + rcx + 1]
    mov r10b, [rsp + 16 + rcx + 2]
    mov r11b, [rsp + 16 + rcx + 3]
    mov bl, r8b
    xor bl, r9b
    xor bl, r10b
    xor bl, r11b                ; t = a0^a1^a2^a3

    mov al, r8b
    xor al, r9b
    call aes_xtime
    xor al, bl
    xor al, r8b
    mov [rsp + rcx + 0], al

    mov al, r9b
    xor al, r10b
    call aes_xtime
    xor al, bl
    xor al, r9b
    mov [rsp + rcx + 1], al

    mov al, r10b
    xor al, r11b
    call aes_xtime
    xor al, bl
    xor al, r10b
    mov [rsp + rcx + 2], al

    mov al, r11b
    xor al, r8b
    call aes_xtime
    xor al, bl
    xor al, r11b
    mov [rsp + rcx + 3], al

    add ecx, 4
    cmp ecx, 16
    jb .mc
    jmp .do_ark

.last_ark:
    mov rax, [rsp + 16]
    mov [rsp], rax
    mov rax, [rsp + 24]
    mov [rsp + 8], rax

.do_ark:
    mov eax, r14d
    shl eax, 4
    mov rdx, [r12 + rax]
    xor [rsp], rdx
    mov rdx, [r12 + rax + 8]
    xor [rsp + 8], rdx

    inc r14d
    cmp r14d, 10
    jbe .round

    mov rdx, [rsp + 32]
    mov rax, [rsp]
    mov [rdx], rax
    mov rax, [rsp + 8]
    mov [rdx + 8], rax

    add rsp, 40
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: ghash_mul_sw(rdi=X16_be, rsi=H16_be) -> overwrites X16_be with X*H in GF(2^128)
ghash_mul_sw:
    push rbx
    push r12
    push r13
    ; Load X and V=H as big-endian 128-bit ints (hi = b[0..7] bswapped, lo = b[8..15] bswapped)
    mov r8, [rdi]
    bswap r8                    ; x_hi
    mov r9, [rdi + 8]
    bswap r9                    ; x_lo
    mov r10, [rsi]
    bswap r10                   ; v_hi
    mov r11, [rsi + 8]
    bswap r11                   ; v_lo
    xor r12d, r12d              ; z_hi = 0
    xor r13d, r13d              ; z_lo = 0
    mov rbx, 0xE100000000000000 ; R constant
    mov ecx, 128
.bit_lp:
    test r8, r8                 ; MSB of X (bit 63 of x_hi)
    jns .no_add
    xor r12, r10
    xor r13, r11
.no_add:
    ; Shift X left by 1
    shld r8, r9, 1
    shl  r9, 1
    ; Shift V right by 1, XOR R if LSB of V was 1
    mov rax, r11
    and eax, 1
    shrd r11, r10, 1
    shr  r10, 1
    test eax, eax
    jz .next
    xor r10, rbx
.next:
    dec ecx
    jnz .bit_lp
    bswap r12
    bswap r13
    mov [rdi], r12
    mov [rdi + 8], r13
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; aes128_ecb_block(rdi=key16, rsi=in16, rdx=out16)
; ----------------------------------------------------------------------------
aes128_ecb_block:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 208                ; [0..175] rk176, [176] in16, [184] out16, [192] key16
    mov [rsp + 192], rdi
    mov [rsp + 176], rsi
    mov [rsp + 184], rdx
    call aes_check_hw
    test eax, eax
    jz .sw
    mov rdi, [rsp + 192]
    mov rsi, rsp
    call aes128_expand_ni
    mov rsi, [rsp + 176]
    movdqu xmm0, [rsi]
    mov rdi, rsp
    call aes128_enc_xmm0_ni
    mov rdx, [rsp + 184]
    movdqu [rdx], xmm0
    jmp .done
.sw:
    mov rdi, [rsp + 192]
    mov rsi, rsp
    call aes128_expand_sw
    mov rdi, rsp
    mov rsi, [rsp + 176]
    mov rdx, [rsp + 184]
    call aes128_enc_block_sw
.done:
    mov rsp, rbp
    pop rbp
    ret

; ----------------------------------------------------------------------------
; Internal unified GCM core:
; aes128_gcm_core(rdi=key16, rsi=iv12, rdx=aad, rcx=aad_len,
;                 r8=in, r9=len, [rbp+16]=out, [rbp+24]=tag16, r10d=is_decrypt)
; Returns 0 on success, -1 on decrypt auth failure.
; ----------------------------------------------------------------------------
aes128_gcm_core:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Align stack to 16 bytes for xmm/movdqa
    and rsp, -16
    sub rsp, 384
    ; Stack layout (all 16-byte aligned):
    ;   [rsp + 0..175]   : rk[11] (176B)
    ;   [rsp + 176..191] : H (reflected if HW, BE if SW)
    ;   [rsp + 192..207] : Y (GHASH accumulator)
    ;   [rsp + 208..223] : S0 = AES(J0)
    ;   [rsp + 224..239] : ctr_blk (16B: iv12 || be32(ctr))
    ;   [rsp + 240..255] : tmp_blk (16B)
    ;   [rsp + 256..271] : expected_tag (16B)
    ;   [rsp + 272]      : aad
    ;   [rsp + 280]      : aad_len
    ;   [rsp + 288]      : in
    ;   [rsp + 296]      : len
    ;   [rsp + 304]      : out
    ;   [rsp + 312]      : tag16
    ;   [rsp + 320]      : is_decrypt (dword)
    ;   [rsp + 324]      : hw_flag (dword)
    ;   [rsp + 328]      : key16
    ;   [rsp + 336]      : iv12

    mov [rsp + 328], rdi
    mov [rsp + 336], rsi
    mov [rsp + 272], rdx
    mov [rsp + 280], rcx
    mov [rsp + 288], r8
    mov [rsp + 296], r9
    mov rax, [rbp + 16]
    mov [rsp + 304], rax
    mov rax, [rbp + 24]
    mov [rsp + 312], rax
    mov [rsp + 320], r10d

    call aes_check_hw
    mov [rsp + 324], eax

    ; Expand AES-128 key
    mov rdi, [rsp + 328]
    mov rsi, rsp
    test eax, eax
    jz .exp_sw
    call aes128_expand_ni
    ; H = bswap128(AES_K(0))
    pxor xmm0, xmm0
    mov rdi, rsp
    call aes128_enc_xmm0_ni
    pshufb xmm0, [rel gcm_bswap_mask]
    movdqa [rsp + 176], xmm0
    jmp .init_j0
.exp_sw:
    call aes128_expand_sw
    pxor xmm0, xmm0
    movdqa [rsp + 240], xmm0
    mov rdi, rsp
    lea rsi, [rsp + 240]
    lea rdx, [rsp + 176]
    call aes128_enc_block_sw

.init_j0:
    ; J0 = iv12 || 0x00000001
    mov rsi, [rsp + 336]
    mov rax, [rsi]
    mov [rsp + 224], rax
    mov eax, [rsi + 8]
    mov [rsp + 232], eax
    mov dword [rsp + 236], 0x01000000   ; be32(1)

    ; S0 = AES_K(J0)
    cmp dword [rsp + 324], 0
    je .s0_sw
    movdqa xmm0, [rsp + 224]
    mov rdi, rsp
    call aes128_enc_xmm0_ni
    movdqa [rsp + 208], xmm0
    jmp .init_ghash
.s0_sw:
    mov rdi, rsp
    lea rsi, [rsp + 224]
    lea rdx, [rsp + 208]
    call aes128_enc_block_sw

.init_ghash:
    ; Y = 0
    pxor xmm0, xmm0
    movdqa [rsp + 192], xmm0

    ; 1. GHASH AAD
    mov r12, [rsp + 272]        ; ptr
    mov r13, [rsp + 280]        ; rem
    call .ghash_buf

    ; If decrypt: GHASH ciphertext FIRST, verify tag, THEN CTR-decrypt!
    cmp dword [rsp + 320], 0
    jne .dec_path

    ; ---- ENCRYPT PATH: CTR-encrypt in->out, then GHASH ciphertext ----
    mov r12, [rsp + 288]        ; in (pt)
    mov r13, [rsp + 304]        ; out (ct)
    mov r14, [rsp + 296]        ; len
    call .ctr_crypt

    ; GHASH ciphertext (out, len)
    mov r12, [rsp + 304]
    mov r13, [rsp + 296]
    call .ghash_buf

    ; Finalize GHASH with length block & output tag = GHASH ^ S0
    call .ghash_final
    mov rdx, [rsp + 312]        ; tag16_out
    movdqa xmm0, [rsp + 256]
    movdqu [rdx], xmm0
    xor eax, eax
    jmp .ret

.dec_path:
    ; ---- DECRYPT PATH: GHASH ciphertext (in, len), verify tag, THEN CTR-decrypt ----
    mov r12, [rsp + 288]        ; in (ct)
    mov r13, [rsp + 296]        ; len
    call .ghash_buf

    call .ghash_final
    ; Constant-time 16-byte compare expected_tag vs tag16_in
    mov rdx, [rsp + 312]
    mov rax, [rdx + 0]
    xor rax, [rsp + 256]
    mov rcx, [rdx + 8]
    xor rcx, [rsp + 264]
    or  rax, rcx
    jnz .auth_fail

    ; Tag valid -> CTR-decrypt in -> out
    mov r12, [rsp + 288]
    mov r13, [rsp + 304]
    mov r14, [rsp + 296]
    call .ctr_crypt
    xor eax, eax
    jmp .ret

.auth_fail:
    mov rax, -1
.ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Local helper: .ghash_buf (r12=ptr, r13=rem, updates [rsp+8+192]=Y)
.ghash_buf:
    ; Note: called via `call`, so frame offsets are shifted by +8!
.gb_full:
    cmp r13, 16
    jb .gb_tail
    cmp dword [rsp + 8 + 324], 0
    je .gb_full_sw
    movdqu xmm0, [r12]
    pshufb xmm0, [rel gcm_bswap_mask]
    pxor   xmm0, [rsp + 8 + 192]
    movdqa xmm1, [rsp + 8 + 176]
    call ghash_mul_pclmul
    movdqa [rsp + 8 + 192], xmm0
    jmp .gb_next
.gb_full_sw:
    mov rax, [r12]
    xor [rsp + 8 + 192], rax
    mov rax, [r12 + 8]
    xor [rsp + 8 + 200], rax
    lea rdi, [rsp + 8 + 192]
    lea rsi, [rsp + 8 + 176]
    call ghash_mul_sw
.gb_next:
    add r12, 16
    sub r13, 16
    jmp .gb_full

.gb_tail:
    test r13, r13
    jz .gb_done
    pxor xmm0, xmm0
    movdqa [rsp + 8 + 240], xmm0
    xor ecx, ecx
.gb_cp:
    mov al, [r12 + rcx]
    mov [rsp + 8 + 240 + rcx], al
    inc ecx
    cmp rcx, r13
    jb .gb_cp
    cmp dword [rsp + 8 + 324], 0
    je .gb_tail_sw
    movdqa xmm0, [rsp + 8 + 240]
    pshufb xmm0, [rel gcm_bswap_mask]
    pxor   xmm0, [rsp + 8 + 192]
    movdqa xmm1, [rsp + 8 + 176]
    call ghash_mul_pclmul
    movdqa [rsp + 8 + 192], xmm0
    ret
.gb_tail_sw:
    mov rax, [rsp + 8 + 240]
    xor [rsp + 8 + 192], rax
    mov rax, [rsp + 8 + 248]
    xor [rsp + 8 + 200], rax
    lea rdi, [rsp + 8 + 192]
    lea rsi, [rsp + 8 + 176]
    call ghash_mul_sw
.gb_done:
    ret

; Local helper: .ghash_final -> stores expected_tag into [rsp+8+256]
.ghash_final:
    ; Length block = be64(aad_len * 8) || be64(len * 8)
    mov rax, [rsp + 8 + 280]
    shl rax, 3
    bswap rax
    mov [rsp + 8 + 240], rax
    mov rax, [rsp + 8 + 296]
    shl rax, 3
    bswap rax
    mov [rsp + 8 + 248], rax

    cmp dword [rsp + 8 + 324], 0
    je .gf_sw
    movdqa xmm0, [rsp + 8 + 240]
    pshufb xmm0, [rel gcm_bswap_mask]
    pxor   xmm0, [rsp + 8 + 192]
    movdqa xmm1, [rsp + 8 + 176]
    call ghash_mul_pclmul
    pshufb xmm0, [rel gcm_bswap_mask]
    pxor   xmm0, [rsp + 8 + 208]        ; ^ S0
    movdqa [rsp + 8 + 256], xmm0
    ret
.gf_sw:
    mov rax, [rsp + 8 + 240]
    xor [rsp + 8 + 192], rax
    mov rax, [rsp + 8 + 248]
    xor [rsp + 8 + 200], rax
    lea rdi, [rsp + 8 + 192]
    lea rsi, [rsp + 8 + 176]
    call ghash_mul_sw
    movdqa xmm0, [rsp + 8 + 192]
    pxor   xmm0, [rsp + 8 + 208]
    movdqa [rsp + 8 + 256], xmm0
    ret

; Local helper: .ctr_crypt (r12=in, r13=out, r14=len, ctr starts at 2)
.ctr_crypt:
    mov ebx, 2                  ; counter = 2
.cc_lp:
    test r14, r14
    jz .cc_done
    mov eax, ebx
    bswap eax
    mov [rsp + 8 + 236], eax
    inc ebx

    cmp dword [rsp + 8 + 324], 0
    je .cc_sw
    movdqa xmm0, [rsp + 8 + 224]
    lea rdi, [rsp + 8 + 0]
    call aes128_enc_xmm0_ni
    cmp r14, 16
    jb .cc_tail_ni
    movdqu xmm1, [r12]
    pxor   xmm0, xmm1
    movdqu [r13], xmm0
    add r12, 16
    add r13, 16
    sub r14, 16
    jmp .cc_lp
.cc_tail_ni:
    movdqa [rsp + 8 + 240], xmm0
    jmp .cc_tail_bytes
.cc_sw:
    lea rdi, [rsp + 8 + 0]
    lea rsi, [rsp + 8 + 224]
    lea rdx, [rsp + 8 + 240]
    call aes128_enc_block_sw
    cmp r14, 16
    jb .cc_tail_bytes
    mov rax, [r12]
    xor rax, [rsp + 8 + 240]
    mov [r13], rax
    mov rax, [r12 + 8]
    xor rax, [rsp + 8 + 248]
    mov [r13 + 8], rax
    add r12, 16
    add r13, 16
    sub r14, 16
    jmp .cc_lp
.cc_tail_bytes:
    xor ecx, ecx
.cc_tb:
    mov al, [r12 + rcx]
    xor al, [rsp + 8 + 240 + rcx]
    mov [r13 + rcx], al
    inc ecx
    cmp rcx, r14
    jb .cc_tb
.cc_done:
    ret

; aes128_gcm_encrypt(rdi=key16, rsi=iv12, rdx=aad, rcx=aad_len, r8=pt, r9=pt_len,
;                    [rsp+8]=ct_out, [rsp+16]=tag16_out) -> rax=0
aes128_gcm_encrypt:
    xor r10d, r10d
    jmp aes128_gcm_core

; aes128_gcm_decrypt(rdi=key16, rsi=iv12, rdx=aad, rcx=aad_len, r8=ct, r9=ct_len,
;                    [rsp+8]=pt_out, [rsp+16]=tag16_in) -> rax=0 ok, -1 auth fail
aes128_gcm_decrypt:
    mov r10d, 1
    jmp aes128_gcm_core


; ============================================================================
; SECTION 2: QUIC Variable-Length Integers (RFC 9000 Section 16)
; ============================================================================

; quic_varint_encode(rdi=dst, rsi=val) -> rax = bytes written (1, 2, 4, or 8)
quic_varint_encode:
    cmp rsi, 63
    ja .v2
    mov [rdi], sil
    mov eax, 1
    ret
.v2:
    cmp rsi, 16383
    ja .v4
    mov eax, esi
    or  eax, 0x4000
    rol ax, 8
    mov [rdi], ax
    mov eax, 2
    ret
.v4:
    cmp rsi, 1073741823
    ja .v8
    mov eax, esi
    or  eax, 0x80000000
    bswap eax
    mov [rdi], eax
    mov eax, 4
    ret
.v8:
    mov rax, rsi
    mov rcx, 0xC000000000000000
    or  rax, rcx
    bswap rax
    mov [rdi], rax
    mov eax, 8
    ret

; quic_varint_decode(rdi=src, rsi=len, rdx=out_val_ptr) -> rax = bytes consumed or -1
quic_varint_decode:
    test rsi, rsi
    jz .err
    movzx eax, byte [rdi]
    mov ecx, eax
    shr ecx, 6                  ; prefix 0..3 -> 1, 2, 4, 8 bytes
    cmp ecx, 0
    je .d1
    cmp ecx, 1
    je .d2
    cmp ecx, 2
    je .d4
    ; 8-byte
    cmp rsi, 8
    jb .err
    mov rax, [rdi]
    bswap rax
    mov r8, 0x3FFFFFFFFFFFFFFF
    and rax, r8
    mov [rdx], rax
    mov eax, 8
    ret
.d1:
    and eax, 0x3F
    mov [rdx], rax
    mov eax, 1
    ret
.d2:
    cmp rsi, 2
    jb .err
    movzx eax, word [rdi]
    rol ax, 8
    and eax, 0x3FFF
    mov [rdx], rax
    mov eax, 2
    ret
.d4:
    cmp rsi, 4
    jb .err
    mov eax, [rdi]
    bswap eax
    and eax, 0x3FFFFFFF
    mov [rdx], rax
    mov eax, 4
    ret
.err:
    mov rax, -1
    ret


; ============================================================================
; SECTION 3: QUIC Key Derivation (RFC 9001 Section 5)
; ============================================================================

; Internal: quic_expand_keyset(rdi=secret32, rsi=key_out, rdx=iv12_out, rcx=hp_out, r8d=key_len)
quic_expand_keyset:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16                 ; 7th arg slot at [rsp] (5 pushes + 8 + 16 = 64, 16B aligned)
    mov rbx, rdi                ; secret32
    mov r12, rsi                ; key_out
    mov r13, rdx                ; iv12_out
    mov r14, rcx                ; hp_out
    mov r15d, r8d               ; key_len (16 or 32)

    ; "quic key"
    mov [rsp], r15
    mov rdi, rbx
    lea rsi, [rel q_lbl_quic_key]
    mov edx, 8
    lea rcx, [rel q_zero32]
    xor r8d, r8d
    mov r9, r12
    call hkdf_expand_label

    ; "quic iv" (always 12)
    mov qword [rsp], 12
    mov rdi, rbx
    lea rsi, [rel q_lbl_quic_iv]
    mov edx, 7
    lea rcx, [rel q_zero32]
    xor r8d, r8d
    mov r9, r13
    call hkdf_expand_label

    ; "quic hp"
    mov [rsp], r15
    mov rdi, rbx
    lea rsi, [rel q_lbl_quic_hp]
    mov edx, 7
    lea rcx, [rel q_zero32]
    xor r8d, r8d
    mov r9, r14
    call hkdf_expand_label

    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; quic_derive_initial_secrets(rdi=dcid, rsi=dcid_len, rdx=c_key16, rcx=c_iv12,
;                             r8=c_hp16, r9=s_key16, [rsp+8]=s_iv12, [rsp+16]=s_hp16) -> rax=0
quic_derive_initial_secrets:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 120                ; [0..31] init_sec, [32..63] c_sec, [64..95] s_sec, [96..111] 7th arg/align
    mov r12, rdx                ; c_key16
    mov r13, rcx                ; c_iv12
    mov r14, r8                 ; c_hp16
    mov r15, r9                 ; s_key16

    ; initial_secret = HKDF-Extract(quic_v1_salt, dcid)
    mov rdx, rdi                ; ikm = dcid
    mov rcx, rsi                ; ikm_len = dcid_len
    lea rdi, [rel quic_v1_salt]
    mov esi, 20
    lea r8,  [rsp + 16]         ; init_sec at [rsp+16..47]
    call hkdf_extract

    ; client_initial_secret = HKDF-Expand-Label(init_sec, "client in", "", 32)
    mov qword [rsp], 32
    lea rdi, [rsp + 16]
    lea rsi, [rel q_lbl_client_in]
    mov edx, 9
    lea rcx, [rel q_zero32]
    xor r8d, r8d
    lea r9,  [rsp + 48]         ; c_sec at [rsp+48..79]
    call hkdf_expand_label

    ; server_initial_secret = HKDF-Expand-Label(init_sec, "server in", "", 32)
    mov qword [rsp], 32
    lea rdi, [rsp + 16]
    lea rsi, [rel q_lbl_server_in]
    mov edx, 9
    lea rcx, [rel q_zero32]
    xor r8d, r8d
    lea r9,  [rsp + 80]         ; s_sec at [rsp+80..111]
    call hkdf_expand_label

    ; Client keys (16B)
    lea rdi, [rsp + 48]
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    mov r8d, 16
    call quic_expand_keyset

    ; Server keys (16B)
    lea rdi, [rsp + 80]
    mov rsi, r15
    mov rdx, [rbp + 16]         ; s_iv12
    mov rcx, [rbp + 24]         ; s_hp16
    mov r8d, 16
    call quic_expand_keyset

    xor eax, eax
    add rsp, 120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


; ============================================================================
; SECTION 4: Generic Out-of-Order Stream Reassembler (CRYPTO & STREAM 0)
; ============================================================================

; Internal: reasm_insert(rdi=rs, rsi=off, rdx=data, rcx=len, r8d=is_fin) -> rax (0 ok, -1 err)
reasm_insert:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [0]=is_fin

    mov rbx, rdi                ; rs
    mov r12, rsi                ; off
    mov r13, rdx                ; data
    mov r14, rcx                ; len
    mov [rsp], r8d

    lea r15, [r12 + r14]        ; end_off = off + len
    test r8d, r8d
    jz .chk_cap
    mov [rbx + RS_FIN_OFF], r15

.chk_cap:
    test r14, r14
    jz .ok
    ; Ensure buffer has capacity >= end_off
    mov rax, [rbx + RS_BUF_CAP]
    cmp r15, rax
    jbe .do_copy
    cmp dword [rbx + RS_GROWABLE], 0
    je .err                     ; fixed buffer overflow
    cmp r15, QUIC_S0_MAX_CAP
    ja .err
    ; Grow mmap buffer (double until >= end_off, capped at 4MB)
.grow_lp:
    shl rax, 1
    cmp rax, r15
    jb .grow_lp
    cmp rax, QUIC_S0_MAX_CAP
    jbe .grow_alloc
    mov rax, QUIC_S0_MAX_CAP
.grow_alloc:
    push rax
    mov rdi, rax
    call mem_alloc_pages
    pop rcx                     ; new_cap
    test rax, rax
    jz .err
    push rax
    push rcx
    mov rdi, rax
    mov rsi, [rbx + RS_BUF_PTR]
    mov rdx, [rbx + RS_BUF_CAP]
    call mem_copy
    mov rdi, [rbx + RS_BUF_PTR]
    mov rsi, [rbx + RS_BUF_CAP]
    call mem_free_pages
    pop rcx
    pop rax
    mov [rbx + RS_BUF_PTR], rax
    mov [rbx + RS_BUF_CAP], rcx

.do_copy:
    ; Copy data into buf_ptr + off
    mov rdi, [rbx + RS_BUF_PTR]
    add rdi, r12
    mov rsi, r13
    mov rdx, r14
    call mem_copy

    ; Update contig_end or insert into out-of-order segment table
    mov rax, [rbx + RS_CONTIG_END]
    cmp r12, rax
    ja .add_seg
    cmp r15, rax
    jbe .ok                     ; completely already covered
    mov [rbx + RS_CONTIG_END], r15

    ; Merge any queued segments now reachable from contig_end
.merge_pass:
    xor r8d, r8d                ; changed = 0
    mov ecx, [rbx + RS_SEG_CNT]
    xor edx, edx                ; i = 0
.merge_lp:
    cmp edx, ecx
    jae .merge_chk
    mov eax, [rbx + RS_SEGS + rdx*8 + 0]    ; seg.start
    cmp rax, [rbx + RS_CONTIG_END]
    ja .merge_next
    mov r9d, [rbx + RS_SEGS + rdx*8 + 4]    ; seg.end
    cmp r9, [rbx + RS_CONTIG_END]
    jbe .merge_rm
    mov [rbx + RS_CONTIG_END], r9
.merge_rm:
    ; Swap-remove segment edx with last segment (ecx - 1)
    dec ecx
    mov [rbx + RS_SEG_CNT], ecx
    mov r10, [rbx + RS_SEGS + rcx*8]
    mov [rbx + RS_SEGS + rdx*8], r10
    mov r8d, 1
    jmp .merge_lp               ; recheck same index
.merge_next:
    inc edx
    jmp .merge_lp
.merge_chk:
    test r8d, r8d
    jnz .merge_pass
    jmp .ok

.add_seg:
    ; Try coalescing with existing segment
    mov ecx, [rbx + RS_SEG_CNT]
    xor edx, edx
.seg_scan:
    cmp edx, ecx
    jae .seg_push
    mov eax, [rbx + RS_SEGS + rdx*8 + 0]    ; s
    mov r9d, [rbx + RS_SEGS + rdx*8 + 4]    ; e
    cmp r15, rax
    jb .seg_next
    cmp r12, r9
    ja .seg_next
    ; Overlap/adjacent: expand [s, e]
    cmp r12, rax
    jae .s_ok
    mov [rbx + RS_SEGS + rdx*8 + 0], r12d
.s_ok:
    cmp r15, r9
    jbe .ok
    mov [rbx + RS_SEGS + rdx*8 + 4], r15d
    jmp .ok
.seg_next:
    inc edx
    jmp .seg_scan
.seg_push:
    cmp ecx, RS_MAX_SEGS
    jae .ok                     ; table full -> peer will retransmit
    mov [rbx + RS_SEGS + rcx*8 + 0], r12d
    mov [rbx + RS_SEGS + rcx*8 + 4], r15d
    inc ecx
    mov [rbx + RS_SEG_CNT], ecx

.ok:
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


; ============================================================================
; SECTION 5: QUIC Packet Protection, Header Protection & Frame Builders
; ============================================================================

; Internal: quic_pn_space_ptr(rdi=qconn, esi=space 0..2) -> rax = PnSpace*
quic_pn_space_ptr:
    imul eax, esi, PN_SIZE
    lea rax, [rdi + QC_PN_INIT + rax]
    ret

; Internal: quic_decode_pn(rdi=largest_pn_i64, rsi=trunc_pn, edx=pn_nbits) -> rax=full_pn
quic_decode_pn:
    test rdi, rdi
    js .first
    lea r8, [rdi + 1]           ; expected_pn = largest_pn + 1
    mov ecx, edx
    mov r9d, 1
    shl r9, cl                  ; pn_win = 1 << pn_nbits
    mov r10, r9
    shr r10, 1                  ; pn_hwin = pn_win >> 1
    lea r11, [r9 - 1]           ; pn_mask
    not r11
    and r11, r8
    or  r11, rsi                ; candidate = (expected & ~mask) | trunc
    mov rax, r8
    sub rax, r10                ; expected - pn_hwin
    cmp r11, rax
    jg .chk_hi
    add r11, r9
    mov rax, r11
    ret
.chk_hi:
    lea rax, [r8 + r10]         ; expected + pn_hwin
    cmp r11, rax
    jle .done
    cmp r11, r9
    jb .done
    sub r11, r9
.done:
    mov rax, r11
    ret
.first:
    mov rax, rsi
    ret

; Internal: quic_record_rx_pn(rdi=pn_space, rsi=full_pn)
; Updates rx_largest_pn and 64-packet rx_pn_mask.
quic_record_rx_pn:
    mov rax, [rdi + PN_RX_LARGEST]
    test rax, rax
    js .first
    cmp rsi, rax
    jg .newer
    ; Older or equal PN: delta = largest - full_pn
    mov rcx, rax
    sub rcx, rsi
    cmp rcx, 64
    jae .done
    mov rdx, 1
    shl rdx, cl
    or  [rdi + PN_RX_MASK], rdx
    ret
.newer:
    mov rcx, rsi
    sub rcx, rax
    cmp rcx, 64
    jae .reset_mask
    shl qword [rdi + PN_RX_MASK], cl
    or  qword [rdi + PN_RX_MASK], 1
    mov [rdi + PN_RX_LARGEST], rsi
    ret
.reset_mask:
    mov qword [rdi + PN_RX_MASK], 1
    mov [rdi + PN_RX_LARGEST], rsi
    ret
.first:
    mov [rdi + PN_RX_LARGEST], rsi
    mov qword [rdi + PN_RX_MASK], 1
.done:
    ret

; Internal: quic_build_nonce(rdi=iv12, rsi=pn64, rdx=out12)
quic_build_nonce:
    mov eax, [rdi]
    mov [rdx], eax
    mov rax, [rdi + 4]
    bswap rsi
    xor rax, rsi
    mov [rdx + 4], rax
    ret

; Internal: quic_hp_mask(rdi=hp_key, rsi=sample16, rdx=mask16_out, ecx=use_chacha)
quic_hp_mask:
    test ecx, ecx
    jnz .chacha
    jmp aes128_ecb_block
.chacha:
    ; RFC 9001 5.4.4: counter = le32(sample[0..3]), nonce = sample[4..15], 64B out
    sub rsp, 72                 ; [0..63] blk64, [64] mask16_out
    mov [rsp + 64], rdx
    mov eax, [rsi]              ; counter_u32
    lea rdx, [rsi + 4]          ; nonce12
    mov esi, eax
    mov rcx, rsp
    call chacha20_block
    mov rdx, [rsp + 64]
    mov rax, [rsp]
    mov [rdx], rax
    mov rax, [rsp + 8]
    mov [rdx + 8], rax
    add rsp, 72
    ret

; Internal: quic_write_ack_frame(rdi=dst, rsi=pn_space) -> rax = bytes written
; Encodes RFC 9000 ACK frame (type 0x02) from rx_largest_pn and rx_pn_mask.
quic_write_ack_frame:
    cmp qword [rsi + PN_RX_LARGEST], 0
    jl .none
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 80                 ; [0..63] pairs (up to 4 * (gap, rlen))

    mov r12, rdi                ; dst start
    mov r13, rdi                ; cursor
    mov rbx, rsi                ; pn_space

    mov byte [r13], 0x02        ; ACK frame
    inc r13

    ; Largest Acknowledged
    mov rdi, r13
    mov rsi, [rbx + PN_RX_LARGEST]
    call quic_varint_encode
    add r13, rax

    ; ACK Delay = 0
    mov byte [r13], 0x00
    inc r13

    ; Scan rx_pn_mask (bit 0 = largest, bit k = largest - k)
    mov r14, [rbx + PN_RX_MASK]
    ; Count leading 1s from bit 0 -> first_range = count - 1
    xor r15d, r15d              ; bit index
.first_ones:
    bt  r14, r15
    jnc .first_done
    inc r15d
    cmp r15d, 64
    jb .first_ones
.first_done:
    lea r8d, [r15d - 1]         ; first_ack_range
    test r15d, r15d
    jnz .scan_gaps
    xor r8d, r8d

.scan_gaps:
    ; Collect up to 4 additional (gap, range_len) pairs
    xor r9d, r9d                ; extra_cnt = 0
.gap_lp:
    cmp r15d, 64
    jae .emit_ranges
    cmp r9d, 4
    jae .emit_ranges
    ; Count consecutive 0s (gap)
    xor r10d, r10d
.z_lp:
    cmp r15d, 64
    jae .emit_ranges
    bt  r14, r15
    jc  .got_gap
    inc r10d
    inc r15d
    jmp .z_lp
.got_gap:
    ; Count consecutive 1s (range)
    xor r11d, r11d
.o_lp:
    cmp r15d, 64
    jae .store_pair
    bt  r14, r15
    jnc .store_pair
    inc r11d
    inc r15d
    jmp .o_lp
.store_pair:
    ; RFC 9000: Gap = zeros - 1, AckRangeLen = ones - 1
    dec r10d
    dec r11d
    mov [rsp + r9*8 + 0], r10d
    mov [rsp + r9*8 + 4], r11d
    inc r9d
    jmp .gap_lp

.emit_ranges:
    ; ACK Range Count
    mov [r13], r9b
    inc r13
    ; First ACK Range
    mov [r13], r8b
    inc r13
    ; Extra (gap, rlen) pairs (all < 64 -> 1-byte varints)
    xor ecx, ecx
.pair_lp:
    cmp ecx, r9d
    jae .done
    mov al, [rsp + rcx*8 + 0]
    mov [r13], al
    mov al, [rsp + rcx*8 + 4]
    mov [r13 + 1], al
    add r13, 2
    inc ecx
    jmp .pair_lp

.done:
    mov dword [rbx + PN_ACK_NEEDED], 0
    mov rax, r13
    sub rax, r12
    add rsp, 80
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.none:
    xor eax, eax
    ret

; Internal: quic_send_packet(rdi=qconn, esi=space 0..2, rdx=payload, rcx=payload_len, r8d=min_pkt_size)
; Builds, encrypts, header-protects, and transmits ONE QUIC packet over UDP.
; Uses 2-byte Packet Number (always >= 4 bytes before tag via PADDING if needed).
; Returns 0 on success, -1 on error.
quic_send_packet:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104
    ; [rsp+0..15]  : 7th/8th args for AEAD
    ; [rsp+16..27] : nonce12
    ; [rsp+32..47] : hp_mask16
    ; [rsp+48]     : keyset ptr
    ; [rsp+56]     : pn_space ptr
    ; [rsp+64]     : pn64
    ; [rsp+72]     : pn_offset
    ; [rsp+80]     : use_chacha (dword)
    ; [rsp+84]     : space (dword)
    ; [rsp+88]     : min_pkt_size (dword)
    ; [rsp+96]     : payload_len (with padding)

    mov rbx, rdi                ; qconn
    mov [rsp + 84], esi         ; space
    mov r12, rdx                ; payload
    mov r13, rcx                ; payload_len
    mov [rsp + 88], r8d         ; min_pkt_size

    ; Select client KeySet and cipher
    xor eax, eax
    cmp esi, 0
    je .ks_init
    cmp esi, 1
    je .ks_hs
    lea r9, [rbx + QC_C_APP]
    mov eax, [rbx + QC_CIPHER]
    jmp .ks_ok
.ks_init:
    lea r9, [rbx + QC_C_INIT]
    jmp .ks_ok
.ks_hs:
    lea r9, [rbx + QC_C_HS]
    mov eax, [rbx + QC_CIPHER]
.ks_ok:
    cmp dword [r9 + KS_VALID], 0
    je .err
    mov [rsp + 48], r9
    mov [rsp + 80], eax

    ; Select PN space and allocate next PN
    mov rdi, rbx
    call quic_pn_space_ptr
    mov [rsp + 56], rax
    mov r10, [rax + PN_TX_NEXT]
    mov [rsp + 64], r10
    inc qword [rax + PN_TX_NEXT]

    ; Build unprotected header in QC_TX_PKT_BUF
    lea r14, [rbx + QC_TX_PKT_BUF]
    mov r15, r14                ; write cursor

    mov esi, [rsp + 84]
    cmp esi, 2
    je .short_hdr

    ; Long Header: Initial (0xC1) or Handshake (0xE1), 2-byte PN
    mov al, 0xC1
    cmp esi, 0
    je .lh_b0
    mov al, 0xE1
.lh_b0:
    mov [r15], al
    inc r15
    ; Version = 0x00000001 (BE)
    mov dword [r15], 0x01000000
    add r15, 4

    ; DCID len + DCID
    mov ecx, [rbx + QC_DCID_LEN]
    mov [r15], cl
    inc r15
    mov rdi, r15
    lea rsi, [rbx + QC_DCID]
    mov edx, ecx
    push rcx
    call mem_copy
    pop rcx
    add r15, rcx

    ; SCID len + SCID
    mov ecx, [rbx + QC_SCID_LEN]
    mov [r15], cl
    inc r15
    mov rdi, r15
    lea rsi, [rbx + QC_SCID]
    mov edx, ecx
    push rcx
    call mem_copy
    pop rcx
    add r15, rcx

    ; If Initial (space==0): Token len + Token
    cmp dword [rsp + 84], 0
    jne .lh_len
    mov ecx, [rbx + QC_RETRY_TOK_LEN]
    mov rdi, r15
    mov esi, ecx
    push rcx
    call quic_varint_encode
    pop rcx
    add r15, rax
    test ecx, ecx
    jz .lh_len
    mov rdi, r15
    lea rsi, [rbx + QC_RETRY_TOK]
    mov edx, ecx
    push rcx
    call mem_copy
    pop rcx
    add r15, rcx

.lh_len:
    ; Compute padded payload length so:
    ;   1) 2 + padded_len >= 4  (for 16B HP sample at pn_off + 4)
    ;   2) total packet >= min_pkt_size (e.g. 1200 for client Initial!)
    ; Reserve 2 bytes for Length varint (holds up to 16383 -> covers all UDP packets <= 4096)
    mov rax, r13
    cmp rax, 2
    jae .pad_chk_min
    mov eax, 2
.pad_chk_min:
    mov ecx, [rsp + 88]
    test ecx, ecx
    jz .write_len_vi
    ; header_so_far + 2(len_vi) + 2(pn) + padded_len + 16(tag) >= min_pkt_size
    mov rdx, r15
    sub rdx, r14
    add rdx, 20                 ; 2 + 2 + 16
    cmp ecx, edx
    jbe .write_len_vi
    sub ecx, edx
    cmp rax, rcx
    jae .write_len_vi
    mov rax, rcx

.write_len_vi:
    mov [rsp + 96], rax         ; padded_payload_len
    ; Encode Length = 2 (pn) + padded_len + 16 (tag) as 2-byte varint (0x4000 | val)
    lea ecx, [eax + 18]
    or  ecx, 0x4000
    rol cx, 8
    mov [r15], cx
    add r15, 2
    jmp .write_pn

.short_hdr:
    ; 1-RTT Short Header: 0x41 (fixed=1, pn_len=2) + DCID
    mov byte [r15], 0x41
    inc r15
    mov ecx, [rbx + QC_DCID_LEN]
    mov rdi, r15
    lea rsi, [rbx + QC_DCID]
    mov edx, ecx
    push rcx
    call mem_copy
    pop rcx
    add r15, rcx

    mov rax, r13
    cmp rax, 2
    jae .sh_len_ok
    mov eax, 2
.sh_len_ok:
    mov [rsp + 96], rax

.write_pn:
    ; Record pn_offset
    mov rax, r15
    sub rax, r14
    mov [rsp + 72], rax

    ; Write 2-byte big-endian PN
    mov rax, [rsp + 64]
    rol ax, 8
    mov [r15], ax
    add r15, 2                  ; r15 = start of ciphertext area; aad_len = r15 - r14

    ; Copy payload into QC_SCRATCH_BUF and zero-pad to padded_payload_len (PADDING frame = 0x00)
    lea rdi, [rbx + QC_SCRATCH_BUF]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    mov rcx, [rsp + 96]
    sub rcx, r13
    jz .do_aead
    lea rdi, [rbx + QC_SCRATCH_BUF]
    add rdi, r13
    mov rsi, rcx
    call mem_zero

.do_aead:
    ; Build 12-byte AEAD nonce
    mov r9, [rsp + 48]          ; KeySet*
    lea rdi, [r9 + KS_IV]
    mov rsi, [rsp + 64]
    lea rdx, [rsp + 16]         ; nonce12
    call quic_build_nonce

    ; AEAD encrypt scratch -> r15, tag -> r15 + padded_len
    mov r9, [rsp + 48]          ; KeySet*
    mov rdx, r14                ; aad = unprotected header
    mov rcx, r15
    sub rcx, r14                ; aad_len
    mov r10, [rsp + 96]         ; pt_len
    mov [rsp + 0], r15          ; 7th arg = ct_out
    lea rax, [r15 + r10]
    mov [rsp + 8], rax          ; 8th arg = tag16_out

    lea rdi, [r9 + KS_KEY]
    lea rsi, [rsp + 16]         ; nonce12
    lea r8,  [rbx + QC_SCRATCH_BUF]
    mov r9,  r10                ; pt_len
    cmp dword [rsp + 80], 0
    jne .enc_chacha
    call aes128_gcm_encrypt
    jmp .apply_hp
.enc_chacha:
    call aead_chacha20_poly1305_encrypt

.apply_hp:
    ; Header protection sample is at r14 + pn_offset + 4
    mov rax, [rsp + 72]
    lea rsi, [r14 + rax + 4]
    mov r9, [rsp + 48]
    lea rdi, [r9 + KS_HP]
    lea rdx, [rsp + 32]         ; hp_mask16
    mov ecx, [rsp + 80]
    call quic_hp_mask

    ; Mask byte 0 (0x0F for Long Header, 0x1F for Short Header)
    movzx eax, byte [rsp + 32]
    mov cl, 0x0F
    cmp dword [rsp + 84], 2
    jne .m_b0
    mov cl, 0x1F
.m_b0:
    and al, cl
    xor [r14], al

    ; Mask 2-byte PN
    mov rcx, [rsp + 72]
    mov al, [rsp + 33]
    xor [r14 + rcx], al
    mov al, [rsp + 34]
    xor [r14 + rcx + 1], al

    ; Send UDP datagram: total_len = (r15 - r14) + padded_len + 16
    mov rdx, r15
    sub rdx, r14
    add rdx, [rsp + 96]
    add rdx, 16
    mov edi, [rbx + QC_FD]
    mov rsi, r14
    xor ecx, ecx                ; flags = 0
    xor r8d, r8d                ; dest_addr = NULL (connected UDP)
    xor r9d, r9d
    call sys_sendto
    test rax, rax
    js .err

    call sys_now_us
    mov [rbx + QC_LAST_TX_US], rax
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: quic_flush_acks(rdi=qconn)
; Sends pending ACKs for Initial/Handshake/1-RTT spaces and pending PATH_RESPONSE / MAX_DATA.
quic_flush_acks:
    push rbx
    push r12
    push r13
    sub rsp, 128                ; small frame assembly buf [0..111]
    mov rbx, rdi

    ; Check spaces 0, 1, 2
    xor r12d, r12d
.sp_lp:
    cmp r12d, 3
    jae .done
    mov rdi, rbx
    mov esi, r12d
    call quic_pn_space_ptr
    mov r13, rax

    ; Check if key valid for this space
    imul ecx, r12d, (KS_SIZE * 2)
    cmp dword [rbx + QC_C_INIT + rcx + KS_VALID], 0
    je .sp_next

    xor edx, edx                ; buf_len = 0
    cmp dword [r13 + PN_ACK_NEEDED], 0
    je .chk_extra
    mov rdi, rsp
    mov rsi, r13
    call quic_write_ack_frame
    mov rdx, rax

.chk_extra:
    ; For 1-RTT space (2), also piggyback PATH_RESPONSE or flow control updates
    cmp r12d, 2
    jne .maybe_send

    cmp dword [rbx + QC_PATH_CHAL_PEND], 0
    je .chk_fc
    mov byte [rsp + rdx], 0x1b  ; PATH_RESPONSE
    mov rax, [rbx + QC_PATH_CHAL_DATA]
    mov [rsp + rdx + 1], rax
    add rdx, 9
    mov dword [rbx + QC_PATH_CHAL_PEND], 0

.chk_fc:
    ; If we received >= 512 KB since last MAX_DATA window, grant +2 MB
    mov rax, [rbx + QC_RX_STREAM_BYTES]
    add rax, 524288
    cmp rax, [rbx + QC_MAX_DATA_SENT]
    jb .maybe_send
    add qword [rbx + QC_MAX_DATA_SENT], (2 * 1024 * 1024)
    ; MAX_DATA (0x10) + varint(new_max)
    mov byte [rsp + rdx], 0x10
    inc rdx
    push rdx
    lea rdi, [rsp + 8 + rdx]
    mov rsi, [rbx + QC_MAX_DATA_SENT]
    call quic_varint_encode
    pop rdx
    add rdx, rax
    ; MAX_STREAM_DATA (0x11) + stream 0 (0x00) + varint(new_max)
    mov byte [rsp + rdx], 0x11
    mov byte [rsp + rdx + 1], 0x00
    add rdx, 2
    push rdx
    lea rdi, [rsp + 8 + rdx]
    mov rsi, [rbx + QC_MAX_DATA_SENT]
    call quic_varint_encode
    pop rdx
    add rdx, rax

.maybe_send:
    test rdx, rdx
    jz .sp_next
    mov rdi, rbx
    mov esi, r12d
    mov rcx, rdx
    mov rdx, rsp
    xor r8d, r8d
    call quic_send_packet

.sp_next:
    inc r12d
    jmp .sp_lp

.done:
    add rsp, 128
    pop r13
    pop r12
    pop rbx
    ret


; ============================================================================
; SECTION 6: TLS 1.3 Handshake State Machine Inside QUIC
; ============================================================================

; Internal: q_sha256_snapshot(rdi=ctx, rsi=out32)
q_sha256_snapshot:
    push rbx
    sub rsp, SHA256_CTX_SIZE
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

; Internal: quic_process_server_hello(rdi=qconn) -> rax (0 ok/need-more, -1 err)
; Checks Initial CRYPTO reassembler for a complete ServerHello message,
; derives Handshake keys immediately so coalesced Handshake packets decrypt!
quic_process_server_hello:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 312
    ; [0..15]    : 7th arg slot
    ; [16..47]   : server_pub[32]
    ; [48..111]  : shared_secret[64]
    ; [112..143] : tmp1[32]
    ; [144..175] : tmp2[32]
    ; [176..207] : th1[32]
    ; [208]      : mlkem_ct_ptr (qword)
    ; [216]      : shared_secret_len (dword)

    mov rbx, rdi
    test dword [rbx + QC_HS_FLAGS], QHS_SH
    jnz .ok

    mov r12, [rbx + QC_REASM_INIT + RS_BUF_PTR]
    mov r13, [rbx + QC_REASM_INIT + RS_CONTIG_END]
    cmp r13, 4
    jb .ok                      ; need more bytes

    cmp byte [r12], 0x02        ; ServerHello
    jne .err
    movzx eax, byte [r12 + 1]
    shl eax, 16
    movzx ecx, byte [r12 + 2]
    shl ecx, 8
    or  eax, ecx
    movzx ecx, byte [r12 + 3]
    or  eax, ecx
    lea r14, [rax + 4]          ; sh_total_len
    cmp r13, r14
    jb .ok                      ; incomplete ServerHello

    ; Hash ServerHello into transcript
    lea rdi, [rbx + QC_TRANSCRIPT]
    mov rsi, r12
    mov rdx, r14
    call sha256_update

    ; Validate ServerHello & check not HelloRetryRequest
    cmp r14, 44
    jb .err
    xor ecx, ecx
    xor eax, eax
    lea rdx, [rel q_hrr_random]
.chk_hrr:
    mov r8b, [r12 + 6 + rcx]
    xor r8b, [rdx + rcx]
    or  al, r8b
    inc ecx
    cmp ecx, 32
    jb .chk_hrr
    test al, al
    jz .err                     ; HRR unsupported

    movzx eax, byte [r12 + 38]  ; sid_len
    lea rcx, [rax + 39]
    lea rdx, [rcx + 5]
    cmp rdx, r14
    ja .err

    ; Cipher suite: 0x1301 (AES-128-GCM) or 0x1303 (ChaCha20-Poly1305)
    cmp byte [r12 + rcx + 0], 0x13
    jne .err
    movzx eax, byte [r12 + rcx + 1]
    cmp al, 0x01
    je .c_aes
    cmp al, 0x03
    jne .err
    mov dword [rbx + QC_CIPHER], 1
    jmp .c_ok
.c_aes:
    mov dword [rbx + QC_CIPHER], 0
.c_ok:
    cmp byte [r12 + rcx + 2], 0x00
    jne .err

    movzx eax, byte [r12 + rcx + 3]
    shl eax, 8
    movzx edx, byte [r12 + rcx + 4]
    or  eax, edx
    add rcx, 5
    lea r8, [rcx + rax]         ; ext_end
    cmp r8, r14
    ja .err

    xor r9d, r9d                ; bit0=key_share, bit1=tls13
.ext_lp:
    lea rax, [rcx + 4]
    cmp rax, r8
    ja .ext_done
    movzx edx, byte [r12 + rcx + 0]
    shl edx, 8
    movzx eax, byte [r12 + rcx + 1]
    or  edx, eax                ; etype
    movzx r10d, byte [r12 + rcx + 2]
    shl r10d, 8
    movzx eax, byte [r12 + rcx + 3]
    or  r10d, eax               ; elen
    add rcx, 4
    lea rax, [rcx + r10]
    cmp rax, r8
    ja .err

    cmp edx, 0x0033             ; key_share
    jne .chk_sv
    cmp r10d, 1124
    je .ks_pq
    cmp r10d, 36
    jne .err
    cmp word [r12 + rcx], 0x1d00 ; x25519 (BE 0x001d)
    jne .err
    cmp word [r12 + rcx + 2], 0x2000 ; len 32 (BE 0x0020)
    jne .err
    push rcx
    push r8
    push r9
    push r10
    lea rdi, [rsp + 32 + 16]    ; server_pub
    lea rsi, [r12 + rcx + 4]
    mov edx, 32
    call mem_copy
    pop r10
    pop r9
    pop r8
    pop rcx
    mov dword [rbx + QC_USED_PQ], 0
    mov dword [rsp + 216], 32
    or  r9d, 1
    jmp .ext_next
.ks_pq:
    cmp word [r12 + rcx], 0xec11 ; X25519MLKEM768 (BE 0x11ec)
    jne .err
    cmp word [r12 + rcx + 2], 0x6004 ; len 1120 (BE 0x0460)
    jne .err
    lea rax, [r12 + rcx + 4]
    mov [rsp + 208], rax        ; mlkem768_ct_ptr
    push rcx
    push r8
    push r9
    push r10
    lea rdi, [rsp + 32 + 16]    ; server_pub
    lea rsi, [r12 + rcx + 4 + 1088]
    mov edx, 32
    call mem_copy
    pop r10
    pop r9
    pop r8
    pop rcx
    mov dword [rbx + QC_USED_PQ], 1
    mov dword [rsp + 216], 64
    or  r9d, 1
    jmp .ext_next
.chk_sv:
    cmp edx, 0x002b
    jne .ext_next
    cmp r10d, 2
    jne .err
    cmp word [r12 + rcx], 0x0403 ; TLS 1.3 (BE 0x0304)
    jne .err
    or  r9d, 2
.ext_next:
    add rcx, r10
    jmp .ext_lp

.ext_done:
    cmp r9d, 3
    jne .err

    ; Compute shared secret: X25519MLKEM768 (64B) or X25519 (32B)
    cmp dword [rbx + QC_USED_PQ], 0
    je .ss_x25519_only
    lea rdi, [rbx + QC_MLKEM_DK]
    mov rsi, [rsp + 208]        ; mlkem768_ct (1088B)
    lea rdx, [rsp + 48]         ; shared_secret[0..31]
    call mlkem768_decaps

    lea rdi, [rsp + 80]         ; shared_secret[32..63]
    lea rsi, [rbx + QC_CLIENT_PRIV]
    lea rdx, [rsp + 16]         ; server_pub
    call x25519_scalarmult
    mov rax, [rsp + 80]
    or  rax, [rsp + 88]
    or  rax, [rsp + 96]
    or  rax, [rsp + 104]
    jz .err
    jmp .ss_ok

.ss_x25519_only:
    lea rdi, [rsp + 48]         ; shared_secret[0..31]
    lea rsi, [rbx + QC_CLIENT_PRIV]
    lea rdx, [rsp + 16]         ; server_pub
    call x25519_scalarmult
    mov rax, [rsp + 48]
    or  rax, [rsp + 56]
    or  rax, [rsp + 64]
    or  rax, [rsp + 72]
    jz .err

.ss_ok:
    ; TLS 1.3 Handshake Key Schedule
    lea rdi, [rel q_zero32]
    mov esi, 32
    lea rdx, [rel q_zero32]
    mov ecx, 32
    lea r8,  [rsp + 112]        ; early_secret
    call hkdf_extract

    mov qword [rsp], 32
    lea rdi, [rsp + 112]
    lea rsi, [rel q_lbl_derived]
    mov edx, 7
    lea rcx, [rel q_sha256_empty]
    mov r8d, 32
    lea r9,  [rsp + 144]        ; derived1
    call hkdf_expand_label

    lea rdi, [rsp + 144]
    mov esi, 32
    lea rdx, [rsp + 48]         ; shared_secret (32B or 64B)
    mov ecx, [rsp + 216]
    lea r8,  [rbx + QC_HS_SECRET]
    call hkdf_extract

    lea rdi, [rbx + QC_TRANSCRIPT]
    lea rsi, [rsp + 176]        ; th1
    call q_sha256_snapshot

    mov qword [rsp], 32
    lea rdi, [rbx + QC_HS_SECRET]
    lea rsi, [rel q_lbl_c_hs]
    mov edx, 12
    lea rcx, [rsp + 176]
    mov r8d, 32
    lea r9,  [rbx + QC_C_HS_SECRET]
    call hkdf_expand_label

    mov qword [rsp], 32
    lea rdi, [rbx + QC_HS_SECRET]
    lea rsi, [rel q_lbl_s_hs]
    mov edx, 12
    lea rcx, [rsp + 176]
    mov r8d, 32
    lea r9,  [rbx + QC_S_HS_SECRET]
    call hkdf_expand_label

    ; Derive QUIC Handshake keys (16B if AES, 32B if ChaCha20)
    mov r15d, 16
    cmp dword [rbx + QC_CIPHER], 0
    je .hs_klen
    mov r15d, 32
.hs_klen:
    lea rdi, [rbx + QC_C_HS_SECRET]
    lea rsi, [rbx + QC_C_HS + KS_KEY]
    lea rdx, [rbx + QC_C_HS + KS_IV]
    lea rcx, [rbx + QC_C_HS + KS_HP]
    mov r8d, r15d
    call quic_expand_keyset
    mov dword [rbx + QC_C_HS + KS_VALID], 1

    lea rdi, [rbx + QC_S_HS_SECRET]
    lea rsi, [rbx + QC_S_HS + KS_KEY]
    lea rdx, [rbx + QC_S_HS + KS_IV]
    lea rcx, [rbx + QC_S_HS + KS_HP]
    mov r8d, r15d
    call quic_expand_keyset
    mov dword [rbx + QC_S_HS + KS_VALID], 1

    or dword [rbx + QC_HS_FLAGS], QHS_SH
    mov dword [rbx + QC_STATE], 1
.ok:
    xor eax, eax
    jmp .ret
.err:
    or dword [rbx + QC_HS_FLAGS], QHS_ERR
    mov rax, -1
.ret:
    push rax
    lea rdi, [rsp + 8 + 48]
    mov esi, 64
    call mem_zero
    pop rax
    add rsp, 312
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: quic_process_hs_crypto(rdi=qconn) -> rax (0 ok, -1 err)
; Parses complete TLS 1.3 handshake messages from QC_REASM_HS (EncryptedExtensions,
; Certificate, CertificateVerify, Finished). Upon Server Finished: runs fail-closed
; X.509 verification, derives 1-RTT application keys, and builds Client Finished!
quic_process_hs_crypto:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 184
    ; [0..15]    : 7th arg slot
    ; [16..47]   : tmp1[32]
    ; [48..79]   : tmp2[32]
    ; [80..111]  : th2[32]
    ; [112..143] : verify_buf[32]

    mov rbx, rdi
    test dword [rbx + QC_HS_FLAGS], QHS_SFIN
    jnz .ok

    mov r12, [rbx + QC_REASM_HS + RS_BUF_PTR]
.msg_lp:
    mov r13d, [rbx + QC_HS_PARSE_POS]
    mov rax, [rbx + QC_REASM_HS + RS_CONTIG_END]
    sub rax, r13
    cmp rax, 4
    jb .ok                      ; wait for header

    movzx r14d, byte [r12 + r13 + 0]    ; msg_type
    movzx r15d, byte [r12 + r13 + 1]
    shl r15d, 16
    movzx ecx, byte [r12 + r13 + 2]
    shl ecx, 8
    or  r15d, ecx
    movzx ecx, byte [r12 + r13 + 3]
    or  r15d, ecx               ; body_len
    lea rcx, [r15 + 4]
    cmp rax, rcx
    jb .ok                      ; wait for full message

    cmp r14d, 20                ; Finished?
    je .handle_sfin

    cmp r14d, 15                ; CertificateVerify?
    jne .hash_msg
    ; Snapshot transcript BEFORE CertificateVerify (RFC 8446 4.4.3)
    lea rdi, [rbx + QC_TRANSCRIPT]
    lea rsi, [rbx + QC_TH_BEFORE_CV]
    call q_sha256_snapshot

.hash_msg:
    ; Hash header + body into transcript
    lea rdi, [rbx + QC_TRANSCRIPT]
    lea rsi, [r12 + r13]
    lea rdx, [r15 + 4]
    call sha256_update

    lea rax, [r13 + 4]          ; body offset inside HS crypto buf
    cmp r14d, 8                 ; EncryptedExtensions
    je .got_ee
    cmp r14d, 11                ; Certificate
    je .got_cert
    cmp r14d, 15                ; CertificateVerify
    je .got_cv
    jmp .adv_msg

.got_ee:
    or dword [rbx + QC_HS_FLAGS], QHS_EE
    jmp .adv_msg
.got_cert:
    mov [rbx + QC_CERT_OFF], eax
    mov [rbx + QC_CERT_LEN], r15d
    or dword [rbx + QC_HS_FLAGS], QHS_CERT
    jmp .adv_msg
.got_cv:
    mov [rbx + QC_CV_OFF], eax
    mov [rbx + QC_CV_LEN], r15d
    or dword [rbx + QC_HS_FLAGS], QHS_CV
.adv_msg:
    lea eax, [r13d + r15d + 4]
    mov [rbx + QC_HS_PARSE_POS], eax
    jmp .msg_lp

.handle_sfin:
    cmp r15d, 32
    jne .err
    ; Snapshot transcript BEFORE Server Finished
    lea rdi, [rbx + QC_TRANSCRIPT]
    lea rsi, [rbx + QC_TH_BEFORE_FIN]
    call q_sha256_snapshot

    ; finished_key = HKDF-Expand-Label(s_hs_secret, "finished", "", 32)
    mov qword [rsp], 32
    lea rdi, [rbx + QC_S_HS_SECRET]
    lea rsi, [rel q_lbl_finished]
    mov edx, 8
    lea rcx, [rel q_zero32]
    xor r8d, r8d
    lea r9,  [rsp + 16]
    call hkdf_expand_label

    ; expected = HMAC-SHA256(finished_key, th_before_fin)
    lea rdi, [rsp + 16]
    mov esi, 32
    lea rdx, [rbx + QC_TH_BEFORE_FIN]
    mov ecx, 32
    lea r8,  [rsp + 112]
    call hmac_sha256

    ; Constant-time 32-byte compare
    lea rdx, [r12 + r13 + 4]
    mov rax, [rdx + 0]
    xor rax, [rsp + 112]
    mov rcx, [rdx + 8]
    xor rcx, [rsp + 120]
    or  rax, rcx
    mov rcx, [rdx + 16]
    xor rcx, [rsp + 128]
    or  rax, rcx
    mov rcx, [rdx + 24]
    xor rcx, [rsp + 136]
    or  rax, rcx
    jnz .err

    ; Hash Server Finished into transcript
    lea rdi, [rbx + QC_TRANSCRIPT]
    lea rsi, [r12 + r13]
    mov edx, 36
    call sha256_update
    lea eax, [r13d + 36]
    mov [rbx + QC_HS_PARSE_POS], eax

    ; ---- FAIL-CLOSED X.509 Verification ----
    cmp dword [rbx + QC_INSECURE], 0
    jne .skip_x509
    cmp dword [rel g_tls_insecure], 0
    jne .skip_x509

    mov eax, [rbx + QC_HS_FLAGS]
    and eax, (QHS_CERT | QHS_CV)
    cmp eax, (QHS_CERT | QHS_CV)
    jne .err

    ; Parse Certificate message body
    mov eax, [rbx + QC_CERT_OFF]
    lea r13, [r12 + rax]        ; cert_body
    mov r14d, [rbx + QC_CERT_LEN]
    cmp r14d, 4
    jb .err
    movzx eax, byte [r13]       ; request_context_len
    lea ecx, [eax + 1]
    lea eax, [ecx + 3]
    cmp eax, r14d
    ja .err
    movzx edx, byte [r13 + rcx + 0]
    shl edx, 16
    movzx eax, byte [r13 + rcx + 1]
    shl eax, 8
    or  edx, eax
    movzx eax, byte [r13 + rcx + 2]
    or  edx, eax                ; list_len
    add ecx, 3
    lea r8d, [ecx + edx]        ; list_end
    cmp r8d, r14d
    ja .err

    lea r9,  [rbx + QC_CERT_PTRS]
    lea r10, [rbx + QC_CERT_LENS]
    xor r11d, r11d
.c_lp:
    cmp ecx, r8d
    jae .c_done
    cmp r11d, 8
    jae .c_done
    lea eax, [ecx + 3]
    cmp eax, r8d
    ja .err
    movzx edx, byte [r13 + rcx + 0]
    shl edx, 16
    movzx eax, byte [r13 + rcx + 1]
    shl eax, 8
    or  edx, eax
    movzx eax, byte [r13 + rcx + 2]
    or  edx, eax
    add ecx, 3
    test edx, edx
    jz .err
    lea eax, [ecx + edx + 2]
    cmp eax, r8d
    ja .err
    lea rax, [r13 + rcx]
    mov [r9 + r11*8], rax
    mov [r10 + r11*4], edx
    inc r11d
    add ecx, edx
    ; skip cert extensions
    movzx edx, byte [r13 + rcx + 0]
    shl edx, 8
    movzx eax, byte [r13 + rcx + 1]
    or  edx, eax
    add ecx, 2
    lea eax, [ecx + edx]
    cmp eax, r8d
    ja .err
    add ecx, edx
    jmp .c_lp

.c_done:
    test r11d, r11d
    jz .err

    mov rdi, r9
    mov rsi, r10
    mov rdx, r11
    lea rcx, [rbx + QC_HOST]
    mov r8d, [rbx + QC_HOST_LEN]
    call x509_verify_chain
    test rax, rax
    jnz .err

    ; Parse & verify CertificateVerify
    mov eax, [rbx + QC_CV_OFF]
    lea r13, [r12 + rax]
    mov r14d, [rbx + QC_CV_LEN]
    cmp r14d, 4
    jb .err
    movzx edx, byte [r13 + 0]
    shl edx, 8
    movzx eax, byte [r13 + 1]
    or  edx, eax                ; sig_alg
    movzx r8d, byte [r13 + 2]
    shl r8d, 8
    movzx eax, byte [r13 + 3]
    or  r8d, eax                ; sig_len
    lea eax, [r8d + 4]
    cmp eax, r14d
    jne .err

    mov rdi, [rbx + QC_CERT_PTRS]
    mov esi, [rbx + QC_CERT_LENS]
    lea rcx, [r13 + 4]
    lea r9,  [rbx + QC_TH_BEFORE_CV]
    call x509_verify_tls_cert_verify
    test rax, rax
    jnz .err

    mov dword [rbx + QC_CERT_VERIFIED], 1
    jmp .derive_app

.skip_x509:
    mov dword [rbx + QC_CERT_VERIFIED], 0

.derive_app:
    ; th2 = transcript through Server Finished
    lea rdi, [rbx + QC_TRANSCRIPT]
    lea rsi, [rsp + 80]         ; th2
    call q_sha256_snapshot

    ; derived2 = HKDF-Expand-Label(hs_secret, "derived", SHA256(""), 32)
    mov qword [rsp], 32
    lea rdi, [rbx + QC_HS_SECRET]
    lea rsi, [rel q_lbl_derived]
    mov edx, 7
    lea rcx, [rel q_sha256_empty]
    mov r8d, 32
    lea r9,  [rsp + 16]
    call hkdf_expand_label

    ; master_secret = HKDF-Extract(derived2, 0*32)
    lea rdi, [rsp + 16]
    mov esi, 32
    lea rdx, [rel q_zero32]
    mov ecx, 32
    lea r8,  [rbx + QC_MASTER_SECRET]
    call hkdf_extract

    ; c_app_secret -> tmp1, s_app_secret -> tmp2
    mov qword [rsp], 32
    lea rdi, [rbx + QC_MASTER_SECRET]
    lea rsi, [rel q_lbl_c_ap]
    mov edx, 12
    lea rcx, [rsp + 80]
    mov r8d, 32
    lea r9,  [rsp + 16]
    call hkdf_expand_label

    mov qword [rsp], 32
    lea rdi, [rbx + QC_MASTER_SECRET]
    lea rsi, [rel q_lbl_s_ap]
    mov edx, 12
    lea rcx, [rsp + 80]
    mov r8d, 32
    lea r9,  [rsp + 48]
    call hkdf_expand_label

    ; Derive 1-RTT Application Traffic Keys
    mov r15d, 16
    cmp dword [rbx + QC_CIPHER], 0
    je .ap_klen
    mov r15d, 32
.ap_klen:
    lea rdi, [rsp + 16]
    lea rsi, [rbx + QC_C_APP + KS_KEY]
    lea rdx, [rbx + QC_C_APP + KS_IV]
    lea rcx, [rbx + QC_C_APP + KS_HP]
    mov r8d, r15d
    call quic_expand_keyset
    mov dword [rbx + QC_C_APP + KS_VALID], 1

    lea rdi, [rsp + 48]
    lea rsi, [rbx + QC_S_APP + KS_KEY]
    lea rdx, [rbx + QC_S_APP + KS_IV]
    lea rcx, [rbx + QC_S_APP + KS_HP]
    mov r8d, r15d
    call quic_expand_keyset
    mov dword [rbx + QC_S_APP + KS_VALID], 1

    ; Build Client Finished message in QC_CFIN_MSG (36 bytes)
    mov qword [rsp], 32
    lea rdi, [rbx + QC_C_HS_SECRET]
    lea rsi, [rel q_lbl_finished]
    mov edx, 8
    lea rcx, [rel q_zero32]
    xor r8d, r8d
    lea r9,  [rsp + 112]
    call hkdf_expand_label

    mov byte [rbx + QC_CFIN_MSG + 0], 0x14
    mov byte [rbx + QC_CFIN_MSG + 1], 0x00
    mov byte [rbx + QC_CFIN_MSG + 2], 0x00
    mov byte [rbx + QC_CFIN_MSG + 3], 0x20
    lea rdi, [rsp + 112]
    mov esi, 32
    lea rdx, [rsp + 80]         ; th2
    mov ecx, 32
    lea r8,  [rbx + QC_CFIN_MSG + 4]
    call hmac_sha256

    or dword [rbx + QC_HS_FLAGS], QHS_SFIN
.ok:
    xor eax, eax
    jmp .ret
.err:
    or dword [rbx + QC_HS_FLAGS], QHS_ERR
    mov rax, -1
.ret:
    add rsp, 184
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


; ============================================================================
; SECTION 7: QUIC Frame Parser & Coalesced Datagram Receiver
; ============================================================================

; Internal: quic_parse_frames(rdi=qconn, esi=space, rdx=pt, rcx=pt_len) -> rax (0 ok, -1 err)
quic_parse_frames:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [0]=vi1, [8]=vi2, [16]=vi3, [24]=space, [28]=ack_elicit

    mov rbx, rdi                ; qconn
    mov [rsp + 24], esi         ; space
    mov r12, rdx                ; cur
    lea r13, [rdx + rcx]        ; end
    mov dword [rsp + 28], 0     ; ack_eliciting = 0

.fr_lp:
    cmp r12, r13
    jae .done
    movzx eax, byte [r12]
    inc r12

    ; 0x00 PADDING
    test al, al
    jz .fr_lp
    ; 0x01 PING
    cmp al, 0x01
    je .fr_ping
    ; 0x02 / 0x03 ACK
    cmp al, 0x02
    je .fr_ack
    cmp al, 0x03
    je .fr_ack
    ; 0x04 RESET_STREAM
    cmp al, 0x04
    je .fr_reset
    ; 0x05 STOP_SENDING
    cmp al, 0x05
    je .fr_skip2
    ; 0x06 CRYPTO
    cmp al, 0x06
    je .fr_crypto
    ; 0x07 NEW_TOKEN
    cmp al, 0x07
    je .fr_new_tok
    ; 0x08..0x0f STREAM
    cmp al, 0x08
    jb .skip_unknown
    cmp al, 0x0f
    jbe .fr_stream
    ; 0x10 MAX_DATA, 0x12/0x13 MAX_STREAMS, 0x14 DATA_BLOCKED, 0x16/0x17 STREAMS_BLOCKED, 0x19 RETIRE_CID
    cmp al, 0x10
    je .fr_skip1
    cmp al, 0x11                ; MAX_STREAM_DATA
    je .fr_skip2
    cmp al, 0x12
    je .fr_skip1
    cmp al, 0x13
    je .fr_skip1
    cmp al, 0x14
    je .fr_skip1
    cmp al, 0x15                ; STREAM_DATA_BLOCKED
    je .fr_skip2
    cmp al, 0x16
    je .fr_skip1
    cmp al, 0x17
    je .fr_skip1
    cmp al, 0x18                ; NEW_CONNECTION_ID
    je .fr_new_cid
    cmp al, 0x19
    je .fr_skip1
    cmp al, 0x1a                ; PATH_CHALLENGE
    je .fr_path_chal
    cmp al, 0x1b                ; PATH_RESPONSE
    je .fr_path_resp
    cmp al, 0x1c                ; CONNECTION_CLOSE (transport)
    je .fr_conn_close
    cmp al, 0x1d                ; CONNECTION_CLOSE (app)
    je .fr_conn_close
    cmp al, 0x1e                ; HANDSHAKE_DONE
    je .fr_hs_done
    cmp al, 0x30                ; DATAGRAM no len
    je .done
    cmp al, 0x31                ; DATAGRAM with len
    je .fr_new_tok
.skip_unknown:
    jmp .done

.fr_ping:
    mov dword [rsp + 28], 1
    jmp .fr_lp

.fr_hs_done:
    mov dword [rsp + 28], 1
    mov dword [rbx + QC_HS_DONE], 1
    jmp .fr_lp

.fr_skip1:
    mov dword [rsp + 28], 1
    call .read_vi
    test rax, rax
    js .done
    jmp .fr_lp

.fr_skip2:
    mov dword [rsp + 28], 1
    call .read_vi
    test rax, rax
    js .done
    call .read_vi
    test rax, rax
    js .done
    jmp .fr_lp

.fr_ack:
    mov r14d, eax               ; save frame type (0x02 or 0x03)
    ; LargestAcked, AckDelay, AckRangeCount, FirstAckRange
    call .read_vi
    test rax, rax
    js .done
    call .read_vi
    test rax, rax
    js .done
    call .read_vi
    test rax, rax
    js .done
    mov r15, [rsp]              ; range_count
    call .read_vi
    test rax, rax
    js .done
.ack_rng:
    test r15, r15
    jz .ack_ecn
    call .read_vi               ; gap
    test rax, rax
    js .done
    call .read_vi               ; range len
    test rax, rax
    js .done
    dec r15
    jmp .ack_rng
.ack_ecn:
    cmp r14d, 0x03
    jne .fr_lp
    call .read_vi
    call .read_vi
    call .read_vi
    jmp .fr_lp

.fr_reset:
    mov dword [rsp + 28], 1
    call .read_vi               ; stream_id
    test rax, rax
    js .done
    mov r14, [rsp]
    call .read_vi               ; err_code
    call .read_vi               ; final_size
    test r14, r14
    jnz .fr_lp
    mov dword [rbx + QC_S0_RESET], 1
    jmp .fr_lp

.fr_new_tok:
    mov dword [rsp + 28], 1
    call .read_vi
    test rax, rax
    js .done
    mov rax, [rsp]
    add r12, rax
    cmp r12, r13
    ja .done
    jmp .fr_lp

.fr_new_cid:
    mov dword [rsp + 28], 1
    call .read_vi               ; seq
    test rax, rax
    js .done
    call .read_vi               ; retire
    test rax, rax
    js .done
    cmp r12, r13
    jae .done
    movzx eax, byte [r12]       ; cid_len
    lea r12, [r12 + rax + 17]   ; 1 + cid_len + 16 reset token
    cmp r12, r13
    ja .done
    jmp .fr_lp

.fr_path_chal:
    mov dword [rsp + 28], 1
    lea rax, [r12 + 8]
    cmp rax, r13
    ja .done
    mov rax, [r12]
    mov [rbx + QC_PATH_CHAL_DATA], rax
    mov dword [rbx + QC_PATH_CHAL_PEND], 1
    add r12, 8
    jmp .fr_lp

.fr_path_resp:
    mov dword [rsp + 28], 1
    add r12, 8
    jmp .fr_lp

.fr_conn_close:
    mov r14d, eax
    call .read_vi               ; error_code
    cmp r14d, 0x1c
    jne .cc_rsn
    call .read_vi               ; frame_type
.cc_rsn:
    call .read_vi               ; reason_len
    mov dword [rbx + QC_PEER_CLOSED], 1
    jmp .done

.fr_crypto:
    mov dword [rsp + 28], 1
    call .read_vi               ; offset
    test rax, rax
    js .done
    mov r14, [rsp]
    call .read_vi               ; length
    test rax, rax
    js .done
    mov r15, [rsp]
    mov rax, r13
    sub rax, r12
    cmp r15, rax
    ja .done

    ; Insert into Initial (0) or Handshake (1) CRYPTO reassembler
    mov eax, [rsp + 24]
    cmp eax, 0
    je .cr_init
    cmp eax, 1
    jne .cr_skip
    lea rdi, [rbx + QC_REASM_HS]
    mov rsi, r14
    mov rdx, r12
    mov rcx, r15
    xor r8d, r8d
    call reasm_insert
    add r12, r15
    mov rdi, rbx
    call quic_process_hs_crypto
    jmp .fr_lp
.cr_init:
    lea rdi, [rbx + QC_REASM_INIT]
    mov rsi, r14
    mov rdx, r12
    mov rcx, r15
    xor r8d, r8d
    call reasm_insert
    add r12, r15
    mov rdi, rbx
    call quic_process_server_hello
    jmp .fr_lp
.cr_skip:
    add r12, r15
    jmp .fr_lp

.fr_stream:
    mov dword [rsp + 28], 1
    mov r14d, eax               ; flags: bit0=FIN, bit1=LEN, bit2=OFF
    call .read_vi               ; stream_id
    test rax, rax
    js .done
    mov r15, [rsp]              ; stream_id
    mov [rsp + 8], r15

    xor eax, eax
    mov [rsp + 16], rax         ; offset = 0
    test r14d, 0x04             ; OFF bit
    jz .st_len
    call .read_vi
    test rax, rax
    js .done
    mov rax, [rsp]
    mov [rsp + 16], rax

.st_len:
    mov rcx, r13
    sub rcx, r12                ; default len = remainder of packet
    test r14d, 0x02             ; LEN bit
    jz .st_data
    call .read_vi
    test rax, rax
    js .done
    mov rcx, [rsp]
    mov rax, r13
    sub rax, r12
    cmp rcx, rax
    ja .done

.st_data:
    ; Track total stream bytes received for flow control
    add [rbx + QC_RX_STREAM_BYTES], rcx
    ; Only reassemble stream 0 (our HTTP/3 bidi request/response stream)
    cmp qword [rsp + 8], 0
    jne .st_skip
    mov dword [rbx + QC_GOT_1RTT_DATA], 1
    push rcx
    lea rdi, [rbx + QC_REASM_S0]
    mov rsi, [rsp + 8 + 16]     ; offset
    mov rdx, r12                ; data
    ; rcx = len
    mov r8d, r14d
    and r8d, 1                  ; is_fin
    call reasm_insert
    pop rcx
.st_skip:
    add r12, rcx
    jmp .fr_lp

.done:
    cmp dword [rsp + 28], 0
    je .ret_ok
    mov rdi, rbx
    mov esi, [rsp + 24]
    call quic_pn_space_ptr
    mov dword [rax + PN_ACK_NEEDED], 1
.ret_ok:
    xor eax, eax
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Local helper: .read_vi -> reads varint at r12..r13 into [rsp+8], advances r12, rax>=0 ok
.read_vi:
    mov rdi, r12
    mov rsi, r13
    sub rsi, r12
    lea rdx, [rsp + 8]
    call quic_varint_decode
    test rax, rax
    js .rvi_err
    add r12, rax
.rvi_err:
    ret

; Internal: quic_process_datagram(rdi=qconn, rsi=dgram, rdx=dgram_len)
; Processes all coalesced QUIC packets inside one received UDP datagram.
quic_process_datagram:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104
    ; [0..15]  : 7th/8th args for AEAD
    ; [16..27] : nonce12
    ; [32..47] : hp_mask16
    ; [48]     : varint tmp
    ; [56]     : pkt_start
    ; [64]     : pkt_end
    ; [72]     : pn_offset
    ; [80]     : space (dword)
    ; [84]     : use_chacha (dword)
    ; [88]     : keyset ptr
    ; [96]     : pn64

    mov rbx, rdi                ; qconn
    mov r12, rsi                ; cur pkt ptr
    lea r13, [rsi + rdx]        ; dgram end

.pkt_lp:
    cmp r12, r13
    jae .done
    mov [rsp + 56], r12         ; pkt_start
    movzx eax, byte [r12]
    test al, 0x80
    jz .short_pkt

    ; ---- LONG HEADER PACKET ----
    lea rcx, [r12 + 7]
    cmp rcx, r13
    ja .done
    ; Check version (must be 0x00000001; 0x00000000 = Version Negotiation -> fail)
    mov ecx, [r12 + 1]
    bswap ecx
    test ecx, ecx
    jz .ver_neg
    cmp ecx, 1
    jne .done

    ; Parse DCID and SCID
    movzx r8d, byte [r12 + 5]   ; dcid_len
    lea r14, [r12 + 6 + r8]
    cmp r14, r13
    jae .done
    movzx r9d, byte [r14]       ; scid_len
    lea r15, [r14 + 1]          ; scid_ptr
    lea r14, [r15 + r9]         ; after SCID
    cmp r14, r13
    ja .done

    ; Packet type = (byte0 >> 4) & 3: 0=Initial, 1=0-RTT, 2=Handshake, 3=Retry
    movzx eax, byte [r12]
    shr eax, 4
    and eax, 3
    cmp eax, 3
    je .handle_retry
    cmp eax, 0
    je .lh_initial
    cmp eax, 2
    je .lh_hs
    jmp .done                   ; ignore 0-RTT

.handle_retry:
    ; Retry packet: token = [r14 .. r13 - 16), new DCID = SCID (r15, r9d)
    cmp dword [rbx + QC_RETRY_DONE], 0
    jne .done
    mov rcx, r13
    sub rcx, r14
    cmp rcx, 16
    jbe .done
    sub rcx, 16                 ; token_len
    cmp rcx, 256
    ja .done
    cmp r9d, 20
    ja .done
    test r9d, r9d
    jz .done
    mov [rbx + QC_DCID_LEN], r9d
    mov [rbx + QC_RETRY_TOK_LEN], ecx
    push rcx
    lea rdi, [rbx + QC_DCID]
    mov rsi, r15
    mov edx, r9d
    call mem_copy
    pop rcx
    lea rdi, [rbx + QC_RETRY_TOK]
    mov rsi, r14
    mov rdx, rcx
    call mem_copy
    ; Re-derive Initial secrets with new DCID
    lea rdi, [rbx + QC_DCID]
    mov esi, [rbx + QC_DCID_LEN]
    lea rdx, [rbx + QC_C_INIT + KS_KEY]
    lea rcx, [rbx + QC_C_INIT + KS_IV]
    lea r8,  [rbx + QC_C_INIT + KS_HP]
    lea r9,  [rbx + QC_S_INIT + KS_KEY]
    lea rax, [rbx + QC_S_INIT + KS_IV]
    mov [rsp + 0], rax
    lea rax, [rbx + QC_S_INIT + KS_HP]
    mov [rsp + 8], rax
    call quic_derive_initial_secrets
    mov dword [rbx + QC_RETRY_DONE], 1
    ; Signal caller to resend Initial by resetting GOT_SCID=0
    jmp .done

.ver_neg:
    or dword [rbx + QC_HS_FLAGS], QHS_ERR
    jmp .done

.lh_initial:
    mov dword [rsp + 80], 0
    mov dword [rsp + 84], 0     ; Initial is always AES-128-GCM
    lea rax, [rbx + QC_S_INIT]
    mov [rsp + 88], rax
    ; Skip Token
    mov rdi, r14
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rsp + 48]
    call quic_varint_decode
    test rax, rax
    js .done
    add r14, rax
    add r14, [rsp + 48]
    cmp r14, r13
    ja .done
    jmp .lh_parse_len

.lh_hs:
    mov dword [rsp + 80], 1
    mov eax, [rbx + QC_CIPHER]
    mov [rsp + 84], eax
    lea rax, [rbx + QC_S_HS]
    mov [rsp + 88], rax

.lh_parse_len:
    ; Save SCID info in case this is first valid Initial packet
    push r15                    ; scid_ptr
    push r9                     ; scid_len
    mov rdi, r14
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rsp + 16 + 48]
    call quic_varint_decode
    pop r9
    pop r15
    test rax, rax
    js .done
    add r14, rax                ; r14 = pn_offset ptr
    mov rcx, [rsp + 48]         ; remaining packet length (pn + ct + tag16)
    lea rax, [r14 + rcx]
    cmp rax, r13
    ja .done
    mov [rsp + 64], rax         ; pkt_end
    mov rax, r14
    sub rax, r12
    mov [rsp + 72], rax         ; pn_offset
    jmp .decrypt_pkt

.short_pkt:
    ; 1-RTT Short Header consumes rest of datagram
    mov dword [rsp + 80], 2
    mov eax, [rbx + QC_CIPHER]
    mov [rsp + 84], eax
    lea rax, [rbx + QC_S_APP]
    mov [rsp + 88], rax
    mov [rsp + 64], r13         ; pkt_end = dgram end
    mov eax, [rbx + QC_DCID_LEN]
    inc eax                     ; pn_offset = 1 + dcid_len (our SCID len! Wait: peer sends OUR scid!)
    ; Note: Server sends OUR SCID in 1-RTT DCID! Our SCID length is QC_SCID_LEN (8).
    mov eax, [rbx + QC_SCID_LEN]
    inc eax
    mov [rsp + 72], rax
    xor r15d, r15d
    xor r9d, r9d

.decrypt_pkt:
    ; Ensure keyset is valid and sample (pn_offset + 4 + 16) fits inside packet
    mov r10, [rsp + 88]
    cmp dword [r10 + KS_VALID], 0
    je .next_pkt
    mov rcx, [rsp + 64]
    sub rcx, r12                ; pkt_len
    mov rax, [rsp + 72]
    add rax, 20                 ; pn_offset + 4 + 16
    cmp rcx, rax
    jb .next_pkt

    ; Remove header protection
    push r15
    push r9
    lea rdi, [r10 + KS_HP]
    mov rax, [rsp + 16 + 72]
    lea rsi, [r12 + rax + 4]    ; sample16
    lea rdx, [rsp + 16 + 32]    ; hp_mask16
    mov ecx, [rsp + 16 + 84]
    call quic_hp_mask
    pop r9
    pop r15

    movzx eax, byte [rsp + 32]
    mov cl, 0x0F
    cmp dword [rsp + 80], 2
    jne .unm_b0
    mov cl, 0x1F
.unm_b0:
    and al, cl
    xor [r12], al

    ; Extract pn_len = (byte0 & 3) + 1 (1..4)
    movzx r14d, byte [r12]
    and r14d, 3
    inc r14d

    ; Unmask PN bytes & read big-endian truncated PN into r11
    mov rcx, [rsp + 72]
    add rcx, r12
    xor r11d, r11d
    xor edx, edx
.unm_pn:
    mov al, [rsp + 33 + rdx]
    xor [rcx + rdx], al
    movzx eax, byte [rcx + rdx]
    shl r11d, 8
    or  r11d, eax
    inc edx
    cmp edx, r14d
    jb .unm_pn

    ; Reconstruct full 64-bit PN
    push r15
    push r9
    mov rdi, rbx
    mov esi, [rsp + 16 + 80]
    call quic_pn_space_ptr
    mov rdi, [rax + PN_RX_LARGEST]
    mov rsi, r11
    mov edx, r14d
    shl edx, 3                  ; pn_nbits = pn_len * 8
    call quic_decode_pn
    mov [rsp + 16 + 96], rax    ; full pn64
    pop r9
    pop r15

    ; Compute aad_len = pn_offset + pn_len, ct_len = pkt_len - aad_len - 16
    mov r8, [rsp + 72]
    add r8, r14                 ; aad_len
    mov r10, [rsp + 64]
    sub r10, r12                ; pkt_len
    sub r10, r8
    sub r10, 16                 ; ct_len
    jl .next_pkt

    ; Build 12-byte nonce
    push r15
    push r9
    push r8
    push r10
    mov r11, [rsp + 32 + 88]    ; KeySet*
    lea rdi, [r11 + KS_IV]
    mov rsi, [rsp + 32 + 96]
    lea rdx, [rsp + 32 + 16]    ; nonce12
    call quic_build_nonce
    pop r10                     ; ct_len
    pop r8                      ; aad_len

    ; Decrypt into QC_SCRATCH_BUF
    mov r11, [rsp + 16 + 88]
    lea rdi, [r11 + KS_KEY]
    lea rsi, [rsp + 16 + 16]    ; nonce12
    mov rdx, r12                ; aad
    mov rcx, r8                 ; aad_len
    lea r8,  [r12 + r8]         ; ct
    mov r9,  r10                ; ct_len
    lea rax, [r8 + r10]         ; tag16_in
    lea r11, [rbx + QC_SCRATCH_BUF] ; pt_out
    push r10                    ; save ct_len (now extra +24 on stack? wait: r15, r9, r10 = 24B -> keep 16B align!)
    sub rsp, 8                  ; total extra pushes = 32B (16B aligned!)
    cmp dword [rsp + 32 + 84], 0
    jne .dec_chacha
    ; aes128_gcm_decrypt: [rsp+8]=pt_out, [rsp+16]=tag16_in -> [rsp+0]=pt_out, [rsp+8]=tag16_in
    sub rsp, 16
    mov [rsp + 0], r11
    mov [rsp + 8], rax
    call aes128_gcm_decrypt
    add rsp, 16
    jmp .dec_chk
.dec_chacha:
    ; aead_chacha20_poly1305_decrypt: [rsp+8]=tag16_in, [rsp+16]=pt_out!
    sub rsp, 16
    mov [rsp + 0], rax
    mov [rsp + 8], r11
    call aead_chacha20_poly1305_decrypt
    add rsp, 16
.dec_chk:
    add rsp, 8
    pop r10                     ; ct_len
    pop r9                      ; scid_len
    pop r15                     ; scid_ptr
    test rax, rax
    jnz .next_pkt               ; auth failure -> discard packet silently per RFC 9001

    ; Valid packet! Record RX PN
    push r10
    push r9
    push r15
    mov rdi, rbx
    mov esi, [rsp + 24 + 80]
    call quic_pn_space_ptr
    mov rdi, rax
    mov rsi, [rsp + 24 + 96]
    call quic_record_rx_pn
    pop r15
    pop r9
    pop r10

    ; If first valid Server Initial, adopt server's SCID as our new DCID!
    cmp dword [rsp + 80], 0
    jne .parse_fr
    cmp dword [rbx + QC_GOT_SCID], 0
    jne .parse_fr
    mov dword [rbx + QC_GOT_SCID], 1
    cmp r9d, 20
    ja .parse_fr
    mov [rbx + QC_DCID_LEN], r9d
    test r9d, r9d
    jz .parse_fr
    push r10
    lea rdi, [rbx + QC_DCID]
    mov rsi, r15
    mov edx, r9d
    call mem_copy
    pop r10

.parse_fr:
    mov rdi, rbx
    mov esi, [rsp + 80]
    lea rdx, [rbx + QC_SCRATCH_BUF]
    mov rcx, r10
    call quic_parse_frames

.next_pkt:
    mov r12, [rsp + 64]
    jmp .pkt_lp

.done:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: quic_poll_recv(rdi=qconn, esi=timeout_ms) -> rax (>0 packets processed, 0 timeout, -1 err)
quic_poll_recv:
    push rbx
    push r12
    sub rsp, 24                 ; pollfd (8B) + align (16+8+24=48)
    mov rbx, rdi
    mov eax, [rbx + QC_FD]
    mov [rsp + 0], eax
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0

    mov rdi, rsp
    mov edx, esi                ; timeout_ms
    mov esi, 1                  ; nfds = 1
    call sys_poll
    cmp rax, -EINTR
    je .timeout
    test rax, rax
    js .err
    jz .timeout
    test word [rsp + 6], (POLLERR | POLLHUP)
    jnz .err

    ; Drain all currently queued UDP datagrams non-blockingly
    xor r12d, r12d
.drain_lp:
    mov edi, [rbx + QC_FD]
    lea rsi, [rbx + QC_RX_PKT_BUF]
    mov edx, 4096
    mov ecx, QUIC_MSG_DONTWAIT
    xor r8d, r8d
    xor r9d, r9d
    call sys_recvfrom
    cmp rax, -EAGAIN
    je .drain_done
    cmp rax, -EINTR
    je .drain_lp
    test rax, rax
    jle .drain_err
    mov rdi, rbx
    lea rsi, [rbx + QC_RX_PKT_BUF]
    mov rdx, rax
    call quic_process_datagram
    inc r12d
    cmp r12d, 32                ; yield back periodically to send ACKs
    jb .drain_lp
.drain_done:
    mov rax, r12
    jmp .ret
.drain_err:
    test r12d, r12d
    jnz .drain_done
.err:
    mov rax, -1
    jmp .ret
.timeout:
    xor eax, eax
.ret:
    add rsp, 24
    pop r12
    pop rbx
    ret


; ============================================================================
; SECTION 8: Public QUIC Client API
; ============================================================================

; Internal: q_is_ipv4_literal(rdi=str, rsi=len) -> eax
q_is_ipv4_literal:
    test rsi, rsi
    jz .yes
    xor ecx, ecx
.lp:
    movzx eax, byte [rdi + rcx]
    cmp al, '.'
    je .ok
    cmp al, '0'
    jb .no
    cmp al, '9'
    ja .no
.ok:
    inc ecx
    cmp rcx, rsi
    jb .lp
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; Internal: quic_send_initial_ch(rdi=qconn) -> rax (0 ok, -1 err)
; Wraps saved ClientHello (QC_CH_BUF, QC_CH_LEN) into one or more CRYPTO frames
; (chunked at 1050 bytes for PQ X25519MLKEM768 ClientHellos) and sends 1200-byte
; padded QUIC v1 Initial packets per RFC 9000 Section 14.1.
quic_send_initial_ch:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1200               ; [0..1199] CRYPTO frame buf (40+8+1200=1248, 16B aligned)
    mov rbx, rdi
    xor r13d, r13d              ; off = 0
    mov r14d, [rbx + QC_CH_LEN] ; total_len

.frag_lp:
    cmp r13d, r14d
    jae .ok
    mov r15d, r14d
    sub r15d, r13d              ; rem
    cmp r15d, 1050
    jbe .chunk_ok
    mov r15d, 1050
.chunk_ok:
    mov r12, rsp                ; cursor
    mov byte [r12], 0x06        ; CRYPTO frame
    inc r12
    mov rdi, r12
    mov esi, r13d               ; offset
    call quic_varint_encode
    add r12, rax
    mov rdi, r12
    mov esi, r15d               ; length
    call quic_varint_encode
    add r12, rax
    mov rdi, r12
    lea rsi, [rbx + QC_CH_BUF]
    add rsi, r13
    mov edx, r15d
    call mem_copy
    add r12, r15
    mov rcx, r12
    sub rcx, rsp                ; total CRYPTO frame len
    mov rdi, rbx
    xor esi, esi                ; space 0 = Initial
    mov rdx, rsp
    mov r8d, QUIC_MAX_UDP_PAYLOAD ; pad each Initial datagram to >= 1200 bytes
    call quic_send_packet
    test rax, rax
    js .ret
    add r13d, r15d
    jmp .frag_lp

.ok:
    xor eax, eax
.ret:
    add rsp, 1200
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: quic_send_client_fin(rdi=qconn) -> rax (0 ok, -1 err)
; Sends Handshake packet containing ACK (if any) + CRYPTO frame with Client Finished.
quic_send_client_fin:
    push rbx
    sub rsp, 112                ; [0..111] frame buf (8+8+112=128, 16B aligned)
    mov rbx, rdi
    xor ecx, ecx                ; pos = 0

    ; Piggyback Handshake ACK if needed
    lea rsi, [rbx + QC_PN_HS]
    cmp qword [rsi + PN_RX_LARGEST], 0
    jl .emit_cfin
    mov rdi, rsp
    call quic_write_ack_frame
    mov rcx, rax

.emit_cfin:
    mov byte [rsp + rcx + 0], 0x06  ; CRYPTO frame
    mov byte [rsp + rcx + 1], 0x00  ; offset = 0
    mov byte [rsp + rcx + 2], 36    ; len = 36
    add rcx, 3
    push rcx
    lea rdi, [rsp + 8 + rcx]
    lea rsi, [rbx + QC_CFIN_MSG]
    mov edx, 36
    call mem_copy
    pop rcx
    add rcx, 36

    mov rdi, rbx
    mov esi, 1                  ; space 1 = Handshake
    mov rdx, rsp
    xor r8d, r8d
    call quic_send_packet
    add rsp, 112
    pop rbx
    ret

; ----------------------------------------------------------------------------
; quic_connect(rdi=ip_net_order, esi=port_host_order, rdx=hostname_cstr, ecx=insecure_flag)
; -> rax = QuicConn* on success, 0 on error.
; ----------------------------------------------------------------------------
quic_connect:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; [rsp+0..15]  : sockaddr_in
    ; [rsp+16]     : ip_net_order (dword)
    ; [rsp+20]     : port_host_order (dword)
    ; [rsp+24]     : hostname_cstr (qword)
    ; [rsp+32]     : insecure_flag (dword)
    ; [rsp+36]     : retx_cnt (dword)
    ; [rsp+40]     : deadline_us (qword)

    mov [rsp + 16], edi
    mov [rsp + 20], esi
    mov [rsp + 24], rdx
    mov [rsp + 32], ecx

    ; Fast-reject IPv4 hosts known not to speak QUIC v1 on UDP 443
    xor r8d, r8d
    lea r9, [rel g_quic_no_h3_ips]
.chk_neg_cache:
    cmp r8d, 16
    jae .neg_miss
    cmp [r9 + r8*4], edi
    je .ret_null
    inc r8d
    jmp .chk_neg_cache
.neg_miss:

    ; Allocate 64 KB QuicConn
    mov edi, QUIC_ALLOC_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .ret_null
    mov rbx, rax
    mov dword [rbx + QC_FD], -1

    call sys_now_us
    mov [rbx + QC_HS_T0], rax
    add rax, 2500000            ; 2.5s total handshake budget
    mov [rsp + 40], rax

    mov eax, [rsp + 32]
    mov [rbx + QC_INSECURE], eax

    ; Initialize PN spaces (rx_largest = -1)
    mov qword [rbx + QC_PN_INIT + PN_RX_LARGEST], -1
    mov qword [rbx + QC_PN_HS   + PN_RX_LARGEST], -1
    mov qword [rbx + QC_PN_APP  + PN_RX_LARGEST], -1
    mov qword [rbx + QC_MAX_DATA_SENT], QUIC_INIT_MAX_DATA

    ; Initialize CRYPTO reassemblers
    lea rax, [rbx + QC_INIT_CRYPTO_BUF]
    mov [rbx + QC_REASM_INIT + RS_BUF_PTR], rax
    mov qword [rbx + QC_REASM_INIT + RS_BUF_CAP], QC_INIT_CRYPTO_CAP
    mov qword [rbx + QC_REASM_INIT + RS_FIN_OFF], -1

    lea rax, [rbx + QC_HS_CRYPTO_BUF]
    mov [rbx + QC_REASM_HS + RS_BUF_PTR], rax
    mov qword [rbx + QC_REASM_HS + RS_BUF_CAP], QC_HS_CRYPTO_CAP
    mov qword [rbx + QC_REASM_HS + RS_FIN_OFF], -1

    ; Allocate stream 0 receive buffer (256 KB growable)
    mov edi, QUIC_S0_INIT_CAP
    call mem_alloc_pages
    test rax, rax
    jz .fail_free
    mov [rbx + QC_REASM_S0 + RS_BUF_PTR], rax
    mov qword [rbx + QC_REASM_S0 + RS_BUF_CAP], QUIC_S0_INIT_CAP
    mov qword [rbx + QC_REASM_S0 + RS_FIN_OFF], -1
    mov dword [rbx + QC_REASM_S0 + RS_GROWABLE], 1

    ; Copy hostname
    mov rdi, [rsp + 24]
    test rdi, rdi
    jz .no_host
    call str_len
    cmp rax, 255
    jb .h_ok
    mov eax, 255
.h_ok:
    mov [rbx + QC_HOST_LEN], eax
    push rax
    lea rdi, [rbx + QC_HOST]
    mov rsi, [rsp + 8 + 24]
    mov rdx, rax
    call mem_copy
    pop rax
    mov byte [rbx + QC_HOST + rax], 0
.no_host:

    ; Open & connect UDP socket
    mov edi, AF_INET
    mov esi, SOCK_DGRAM
    xor edx, edx
    call sys_socket
    test rax, rax
    js .fail_free
    mov [rbx + QC_FD], eax

    mov word [rsp + 0], AF_INET
    mov eax, [rsp + 20]
    rol ax, 8
    mov [rsp + 2], ax
    mov eax, [rsp + 16]
    mov [rsp + 4], eax
    mov qword [rsp + 8], 0

    mov edi, [rbx + QC_FD]
    mov rsi, rsp
    mov edx, 16
    call sys_connect
    test rax, rax
    js .fail_free

    ; Generate 8-byte random DCID, 8-byte random SCID, and 32-byte X25519 private key
    mov dword [rbx + QC_DCID_LEN], 8
    mov dword [rbx + QC_SCID_LEN], 8
    lea rdi, [rbx + QC_DCID]
    mov esi, 8
    xor edx, edx
    call sys_getrandom
    cmp rax, 8
    jne .fail_free

    lea rdi, [rbx + QC_SCID]
    mov esi, 8
    xor edx, edx
    call sys_getrandom
    cmp rax, 8
    jne .fail_free

    lea rdi, [rbx + QC_CLIENT_PRIV]
    mov esi, 32
    xor edx, edx
    call sys_getrandom
    cmp rax, 32
    jne .fail_free

    lea rdi, [rbx + QC_CLIENT_PUB]
    lea rsi, [rbx + QC_CLIENT_PRIV]
    call x25519_base

    ; Generate ephemeral ML-KEM-768 keypair (ek=1184B, dk=2400B)
    lea rdi, [rbx + QC_SCRATCH_BUF]
    mov esi, 64
    xor edx, edx
    call sys_getrandom
    cmp rax, 64
    jne .fail_free

    lea rdi, [rbx + QC_SCRATCH_BUF]
    lea rsi, [rbx + QC_MLKEM_EK]
    lea rdx, [rbx + QC_MLKEM_DK]
    call mlkem768_keygen

    lea rdi, [rbx + QC_SCRATCH_BUF]
    mov esi, 64
    call mem_zero

    ; Derive Initial secrets from client's random DCID
    sub rsp, 16
    lea rax, [rbx + QC_S_INIT + KS_IV]
    mov [rsp + 0], rax
    lea rax, [rbx + QC_S_INIT + KS_HP]
    mov [rsp + 8], rax
    lea rdi, [rbx + QC_DCID]
    mov esi, 8
    lea rdx, [rbx + QC_C_INIT + KS_KEY]
    lea rcx, [rbx + QC_C_INIT + KS_IV]
    lea r8,  [rbx + QC_C_INIT + KS_HP]
    lea r9,  [rbx + QC_S_INIT + KS_KEY]
    call quic_derive_initial_secrets
    add rsp, 16
    mov dword [rbx + QC_C_INIT + KS_VALID], 1
    mov dword [rbx + QC_S_INIT + KS_VALID], 1

    ; Build TLS 1.3 ClientHello into QC_CH_BUF (with 4-byte handshake header)
    lea r14, [rbx + QC_CH_BUF]
    lea r12, [r14 + 4]          ; body start
    mov byte [r12 + 0], 0x03    ; legacy_version 0x0303
    mov byte [r12 + 1], 0x03
    add r12, 2

    ; 32-byte random
    mov rdi, r12
    mov esi, 32
    xor edx, edx
    call sys_getrandom
    cmp rax, 32
    jne .fail_free
    add r12, 32

    ; RFC 9001 8.4: legacy_session_id MUST be empty (0) in QUIC
    mov byte [r12], 0x00
    inc r12

    ; cipher_suites: TLS_AES_128_GCM_SHA256 (0x1301) + TLS_CHACHA20_POLY1305_SHA256 (0x1303)
    mov byte [r12 + 0], 0x00
    mov byte [r12 + 1], 0x04
    mov byte [r12 + 2], 0x13
    mov byte [r12 + 3], 0x01
    mov byte [r12 + 4], 0x13
    mov byte [r12 + 5], 0x03
    ; compression methods: null
    mov byte [r12 + 6], 0x01
    mov byte [r12 + 7], 0x00
    add r12, 8

    ; Reserve 2 bytes for extensions length
    mov r13, r12
    add r12, 2

    ; Extension 0x0000: SNI (if non-empty and not IPv4 literal)
    lea rdi, [rbx + QC_HOST]
    mov esi, [rbx + QC_HOST_LEN]
    test esi, esi
    jz .ch_no_sni
    call q_is_ipv4_literal
    test eax, eax
    jnz .ch_no_sni
    mov ecx, [rbx + QC_HOST_LEN]
    mov word [r12 + 0], 0x0000
    lea eax, [ecx + 5]
    rol ax, 8
    mov [r12 + 2], ax
    lea eax, [ecx + 3]
    rol ax, 8
    mov [r12 + 4], ax
    mov byte [r12 + 6], 0x00
    mov eax, ecx
    rol ax, 8
    mov [r12 + 7], ax
    add r12, 9
    push rcx
    mov rdi, r12
    lea rsi, [rbx + QC_HOST]
    mov edx, ecx
    call mem_copy
    pop rcx
    add r12, rcx
.ch_no_sni:

    ; Extension 0x0033: key_share: X25519MLKEM768 (0x11EC, 1216B) + x25519 (0x001D, 32B)
    mov byte [r12 + 0], 0x00
    mov byte [r12 + 1], 0x33
    mov byte [r12 + 2], 0x04
    mov byte [r12 + 3], 0xea    ; ext len = 1258
    mov byte [r12 + 4], 0x04
    mov byte [r12 + 5], 0xe8    ; client_shares len = 1256
    mov byte [r12 + 6], 0x11
    mov byte [r12 + 7], 0xec    ; group = X25519MLKEM768
    mov byte [r12 + 8], 0x04
    mov byte [r12 + 9], 0xc0    ; key_exchange len = 1216 (1184 + 32)
    add r12, 10
    mov rdi, r12
    lea rsi, [rbx + QC_MLKEM_EK]
    mov edx, 1184
    call mem_copy
    add r12, 1184
    mov rdi, r12
    lea rsi, [rbx + QC_CLIENT_PUB]
    mov edx, 32
    call mem_copy
    add r12, 32
    ; Fallback x25519 (0x001D, 32B)
    mov byte [r12 + 0], 0x00
    mov byte [r12 + 1], 0x1d
    mov byte [r12 + 2], 0x00
    mov byte [r12 + 3], 0x20
    add r12, 4
    mov rdi, r12
    lea rsi, [rbx + QC_CLIENT_PUB]
    mov edx, 32
    call mem_copy
    add r12, 32

    ; Static extensions (supported_versions, supported_groups, sig_algs, ALPN "h3")
    mov rdi, r12
    lea rsi, [rel q_ch_ext_static]
    mov edx, Q_CH_EXT_STATIC_LEN
    call mem_copy
    add r12, Q_CH_EXT_STATIC_LEN

    ; Extension 0x0039: quic_transport_parameters
    mov byte [r12 + 0], 0x00
    mov byte [r12 + 1], 0x39
    mov eax, Q_TP_STATIC_LEN + 10
    rol ax, 8
    mov [r12 + 2], ax
    add r12, 4
    mov rdi, r12
    lea rsi, [rel q_tp_static]
    mov edx, Q_TP_STATIC_LEN
    call mem_copy
    add r12, Q_TP_STATIC_LEN
    ; 0x0f initial_source_connection_id (len 8 + scid[8])
    mov byte [r12 + 0], 0x0f
    mov byte [r12 + 1], 0x08
    mov rax, [rbx + QC_SCID]
    mov [r12 + 2], rax
    add r12, 10

    ; Fill extensions length
    mov rax, r12
    sub rax, r13
    sub rax, 2
    rol ax, 8
    mov [r13], ax

    ; Fill 4-byte TLS Handshake header
    mov rax, r12
    sub rax, r14
    mov [rbx + QC_CH_LEN], eax
    sub eax, 4
    mov byte [r14 + 0], 0x01    ; ClientHello
    mov byte [r14 + 1], 0x00
    rol ax, 8
    mov [r14 + 2], ax

    ; Initialize SHA-256 transcript & hash ClientHello
    lea rdi, [rbx + QC_TRANSCRIPT]
    call sha256_init
    lea rdi, [rbx + QC_TRANSCRIPT]
    mov rsi, r14
    mov edx, [rbx + QC_CH_LEN]
    call sha256_update

    ; Send Initial packet with ClientHello!
    mov rdi, rbx
    call quic_send_initial_ch
    test rax, rax
    js .fail_free
    mov dword [rsp + 36], 0     ; retx_cnt = 0

    ; Handshake event loop until Server Finished verified + Client Finished sent
.hs_loop:
    test dword [rbx + QC_HS_FLAGS], QHS_ERR
    jnz .fail_free
    cmp dword [rbx + QC_PEER_CLOSED], 0
    jne .fail_free

    ; If Server Finished verified, send Initial ACK (if pending) + Client Finished & succeed!
    test dword [rbx + QC_HS_FLAGS], QHS_SFIN
    jnz .hs_complete

    ; Check Retry triggered (QC_RETRY_DONE == 1 and not yet resent)
    cmp dword [rbx + QC_RETRY_DONE], 1
    jne .hs_poll
    mov dword [rbx + QC_RETRY_DONE], 2
    mov rdi, rbx
    call quic_send_initial_ch
    test rax, rax
    js .fail_free

.hs_poll:
    ; Send any pending Initial/Handshake ACKs promptly
    mov rdi, rbx
    call quic_flush_acks

    ; Check deadline
    call sys_now_us
    cmp rax, [rsp + 40]
    jae .fail_free

    mov rdi, rbx
    mov esi, 200                ; 200 ms poll timeout
    call quic_poll_recv
    test rax, rax
    js .fail_free
    jg .hs_loop

    ; Timeout without packet: retransmit Initial if SH not yet received
    test dword [rbx + QC_HS_FLAGS], QHS_SH
    jnz .hs_loop
    inc dword [rsp + 36]
    cmp dword [rsp + 36], 2
    ja .no_h3_cache_fail
    mov rdi, rbx
    call quic_send_initial_ch
    test rax, rax
    js .fail_free
    jmp .hs_loop

.no_h3_cache_fail:
    ; Remember this IP does not answer QUIC v1 so subresources skip UDP timeout
    mov eax, [rel g_quic_no_h3_idx]
    and eax, 15
    lea rcx, [rel g_quic_no_h3_ips]
    mov edx, [rsp + 16]
    mov [rcx + rax*4], edx
    inc eax
    and eax, 15
    mov [rel g_quic_no_h3_idx], eax
    jmp .fail_free

.hs_complete:
    ; Flush Initial ACK if still needed, then send Client Finished in Handshake packet
    mov rdi, rbx
    call quic_flush_acks
    mov rdi, rbx
    call quic_send_client_fin
    test rax, rax
    js .fail_free
    mov dword [rbx + QC_CFIN_SENT], 1
    mov dword [rbx + QC_STATE], 2

    call sys_now_us
    sub rax, [rbx + QC_HS_T0]
    mov [rbx + QC_HS_US], eax

    mov rax, rbx
    jmp .ret

.fail_free:
    mov rdi, rbx
    call quic_close
.ret_null:
    xor eax, eax
.ret:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; quic_stream_send(rdi=qconn, rsi=stream_id, rdx=data, rcx=len, r8d=fin) -> rax (0 ok, <0 err)
; Sends STREAM frames on stream_id (supports stream 0 & stream 2) over 1-RTT packets.
; ----------------------------------------------------------------------------
quic_stream_send:
    test rdi, rdi
    jz .err_fast
    cmp dword [rdi + QC_STATE], 2
    jne .err_fast
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1288               ; [0..1247] frame buf, [1248] stream_id, [1256] fin, [1264] off_ptr

    mov rbx, rdi                ; qconn
    mov [rsp + 1248], rsi       ; stream_id
    mov r12, rdx                ; data
    mov r13, rcx                ; rem len
    mov [rsp + 1256], r8d       ; fin

    ; Select stream tx offset pointer
    lea rax, [rbx + QC_S0_TX_OFF]
    test rsi, rsi
    jz .got_off
    lea rax, [rbx + QC_S2_TX_OFF]
.got_off:
    mov [rsp + 1264], rax

    ; If stream 0 & first write fits in 4 KB, save copy for potential retransmit
    test rsi, rsi
    jnz .send_lp
    cmp qword [rax], 0
    jne .send_lp
    cmp r13, 4096
    ja .send_lp
    mov [rbx + QC_S0_SAVED_LEN], r13d
    mov [rbx + QC_S0_FIN_SENT], r8d
    test r13, r13
    jz .send_lp
    lea rdi, [rbx + QC_S0_SAVED_BUF]
    mov rsi, r12
    mov rdx, r13
    call mem_copy

.send_lp:
    ; Chunk size <= 1100 bytes so 1-RTT packet stays <= 1200 bytes
    mov r14, r13
    cmp r14, 1100
    jbe .chunk_ok
    mov r14d, 1100
.chunk_ok:
    mov r15, rsp                ; frame cursor
    ; Piggyback 1-RTT ACK if needed
    lea rsi, [rbx + QC_PN_APP]
    cmp dword [rsi + PN_ACK_NEEDED], 0
    je .mk_st
    mov rdi, r15
    call quic_write_ack_frame
    add r15, rax

.mk_st:
    ; STREAM frame type: 0x0a (LEN=1) | (OFF=0x04 if off>0) | (FIN=0x01 if last chunk & fin)
    mov r8, [rsp + 1264]
    mov r9, [r8]                ; cur tx offset
    mov al, 0x0a
    test r9, r9
    jz .no_off_bit
    or  al, 0x04
.no_off_bit:
    cmp r14, r13
    jb .no_fin_bit
    cmp dword [rsp + 1256], 0
    je .no_fin_bit
    or  al, 0x01
.no_fin_bit:
    mov [r15], al
    inc r15

    ; Stream ID varint
    mov rdi, r15
    mov rsi, [rsp + 1248]
    call quic_varint_encode
    add r15, rax

    ; Offset varint (if > 0)
    mov r8, [rsp + 1264]
    mov r9, [r8]
    test r9, r9
    jz .emit_slen
    mov rdi, r15
    mov rsi, r9
    call quic_varint_encode
    add r15, rax

.emit_slen:
    ; Length varint
    mov rdi, r15
    mov rsi, r14
    call quic_varint_encode
    add r15, rax

    ; Copy data chunk
    test r14, r14
    jz .do_tx
    mov rdi, r15
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    add r15, r14

.do_tx:
    mov rdi, rbx
    mov esi, 2                  ; space 2 = 1-RTT
    mov rdx, rsp
    mov rcx, r15
    sub rcx, rsp
    xor r8d, r8d
    call quic_send_packet
    test rax, rax
    js .err

    mov r8, [rsp + 1264]
    add [r8], r14
    add r12, r14
    sub r13, r14
    test r13, r13
    jnz .send_lp

    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 1288
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.err_fast:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; quic_stream_recv(rdi=qconn, rsi=stream_id, rdx=buf, rcx=max_len, r8=fin_out_ptr)
; -> rax = bytes read (>0), 0 on FIN, <0 on error/timeout.
; ----------------------------------------------------------------------------
quic_stream_recv:
    test rdi, rdi
    jz .err_fast
    cmp dword [rdi + QC_STATE], 2
    jne .err_fast
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [0]=deadline_us, [8]=idle_polls

    mov rbx, rdi                ; qconn
    mov r12, rdx                ; buf
    mov r13, rcx                ; max_len
    mov r14, r8                 ; fin_out_ptr
    test r14, r14
    jz .no_fin_clr
    mov dword [r14], 0
.no_fin_clr:
    call sys_now_us
    add rax, 6000000            ; 6s receive timeout
    mov [rsp + 0], rax
    mov dword [rsp + 8], 0

.loop:
    ; Check if contiguous unread bytes are ready in stream 0 reassembler
    mov rax, [rbx + QC_REASM_S0 + RS_CONTIG_END]
    mov rcx, [rbx + QC_REASM_S0 + RS_READ_POS]
    sub rax, rcx
    test rax, rax
    jnz .deliver

    ; Check if FIN reached
    mov rdx, [rbx + QC_REASM_S0 + RS_FIN_OFF]
    test rdx, rdx
    js .chk_closed
    cmp rcx, rdx
    jb .chk_closed
    test r14, r14
    jz .ret_fin
    mov dword [r14], 1
.ret_fin:
    xor eax, eax
    jmp .ret

.chk_closed:
    cmp dword [rbx + QC_S0_RESET], 0
    jne .err
    cmp dword [rbx + QC_PEER_CLOSED], 0
    jne .err

    ; Flush pending ACKs / flow control updates
    mov rdi, rbx
    call quic_flush_acks

    ; Check deadline
    call sys_now_us
    cmp rax, [rsp + 0]
    jae .err

    mov rdi, rbx
    mov esi, 250
    call quic_poll_recv
    test rax, rax
    js .err
    jg .loop

    ; Timeout tick: if no 1-RTT response yet, retransmit Client Finished + Stream 0 request
    inc dword [rsp + 8]
    cmp dword [rbx + QC_GOT_1RTT_DATA], 0
    jne .loop
    cmp dword [rbx + QC_S0_RETX_CNT], 2
    jae .loop
    cmp dword [rsp + 8], 2
    jb .loop
    mov dword [rsp + 8], 0
    inc dword [rbx + QC_S0_RETX_CNT]
    ; Retransmit Client Finished (in case server lost it)
    mov rdi, rbx
    call quic_send_client_fin
    ; Retransmit Stream 0 request from offset 0
    mov ecx, [rbx + QC_S0_SAVED_LEN]
    test ecx, ecx
    jz .loop
    mov qword [rbx + QC_S0_TX_OFF], 0
    mov rdi, rbx
    xor esi, esi
    lea rdx, [rbx + QC_S0_SAVED_BUF]
    mov r8d, [rbx + QC_S0_FIN_SENT]
    call quic_stream_send
    jmp .loop

.deliver:
    ; Copy min(avail, max_len) bytes to caller
    mov r15, rax
    cmp r15, r13
    jbe .take_ok
    mov r15, r13
.take_ok:
    mov rdi, r12
    mov rsi, [rbx + QC_REASM_S0 + RS_BUF_PTR]
    add rsi, [rbx + QC_REASM_S0 + RS_READ_POS]
    mov rdx, r15
    call mem_copy

    add [rbx + QC_REASM_S0 + RS_READ_POS], r15
    ; Check if we just consumed through FIN
    mov rdx, [rbx + QC_REASM_S0 + RS_FIN_OFF]
    test rdx, rdx
    js .deliver_ret
    cmp [rbx + QC_REASM_S0 + RS_READ_POS], rdx
    jb .deliver_ret
    test r14, r14
    jz .deliver_ret
    mov dword [r14], 1
.deliver_ret:
    ; Flush ACK promptly if needed
    mov rdi, rbx
    call quic_flush_acks
    mov rax, r15
    jmp .ret

.err:
    mov rax, -1
.ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.err_fast:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; quic_is_cert_verified(rdi=qconn) -> eax
; ----------------------------------------------------------------------------
quic_is_cert_verified:
    xor eax, eax
    test rdi, rdi
    jz .done
    mov eax, [rdi + QC_CERT_VERIFIED]
.done:
    ret

; ----------------------------------------------------------------------------
; quic_is_pq(rdi=qconn) -> eax
; ----------------------------------------------------------------------------
quic_is_pq:
    xor eax, eax
    test rdi, rdi
    jz .done
    mov eax, [rdi + QC_USED_PQ]
.done:
    ret

; ----------------------------------------------------------------------------
; quic_get_hs_us(rdi=qconn) -> eax
; ----------------------------------------------------------------------------
quic_get_hs_us:
    xor eax, eax
    test rdi, rdi
    jz .done
    mov eax, [rdi + QC_HS_US]
.done:
    ret

; ----------------------------------------------------------------------------
; quic_close(rdi=qconn)
; Sends best-effort CONNECTION_CLOSE, closes UDP fd, frees buffers & wipes keys.
; ----------------------------------------------------------------------------
quic_close:
    test rdi, rdi
    jz .done
    push rbx
    sub rsp, 16
    mov rbx, rdi

    ; Best-effort 1-RTT CONNECTION_CLOSE (0x1c, err=0, frame=0, reason=0)
    cmp dword [rbx + QC_STATE], 2
    jne .close_fd
    mov dword [rsp], 0x0000001c
    mov rdi, rbx
    mov esi, 2
    mov rdx, rsp
    mov ecx, 4
    xor r8d, r8d
    call quic_send_packet

.close_fd:
    mov edi, [rbx + QC_FD]
    test edi, edi
    js .free_s0
    call sys_close
    mov dword [rbx + QC_FD], -1

.free_s0:
    mov rdi, [rbx + QC_REASM_S0 + RS_BUF_PTR]
    mov rsi, [rbx + QC_REASM_S0 + RS_BUF_CAP]
    test rdi, rdi
    jz .free_qc
    call mem_free_pages

.free_qc:
    ; Wipe key material (X25519/TLS keys + ML-KEM dk) & free 96 KB QuicConn
    mov rdi, rbx
    mov esi, 1600
    call mem_zero
    lea rdi, [rbx + QC_MLKEM_DK]
    mov esi, 2400
    call mem_zero
    mov rdi, rbx
    mov esi, QUIC_ALLOC_SIZE
    call mem_free_pages

    add rsp, 16
    pop rbx
.done:
    ret

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
