; src/net/x509.asm - Pure x86-64 NASM X.509 Certificate Verification & Crypto
; Implements:
;   - FIPS 180-4 SHA-384 (native 64-bit, 80 rounds, 128-byte blocks)
;   - Unified multi-limb Big-Integer & CIOS Montgomery engine (up to 4096-bit)
;   - RSA PKCS#1 v1.5 & RSA-PSS (SHA-256 / SHA-384, up to RSA-4096)
;   - ECDSA NIST P-256 (secp256r1) & P-384 (secp384r1) in Jacobian Montgomery coords
;   - ASN.1 DER TLV & X.509v3 parser (UTCTime/GeneralizedTime, SAN/CN, SPKI, BC)
;   - System Trust Store loader (/etc/ssl/certs/ca-certificates.crt, PEM Base64)
;   - RFC 6125 hostname/wildcard verification, chain verification, TLS 1.3 CertVerify
; Zero C, zero libc, zero external libraries. System V AMD64 ABI.

%include "syscall.inc"
%include "abi.inc"

%ifdef AARCH64
extern android_load_cas
%endif
extern sys_openat, sys_fstat, sys_read_full, sys_close, sys_now_unix_sec
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero, mem_cmp
extern str_casecmp
extern sha256_oneshot

; ============================================================================
; Constants & Internal Struct Layouts
; ============================================================================

%define MAX_LIMBS           64          ; 64 * 64-bit = 4096 bits
%define MAX_BN_BYTES        512         ; 64 * 8
%define MAX_TRUST_ROOTS     256

; TrustRoot struct (48 bytes)
%define TR_DER_PTR          0
%define TR_DER_LEN          8
%define TR_SUBJ_PTR         16
%define TR_SUBJ_LEN         24
%define TR_SPKI_PTR         32
%define TR_SPKI_LEN         40
%define TR_SIZE             48

; ASN.1 TLV struct (32 bytes)
%define TLV_TAG             0           ; qword (low byte = tag)
%define TLV_VAL_PTR         8           ; qword
%define TLV_VAL_LEN         16          ; qword
%define TLV_RAW_PTR         24          ; qword
%define TLV_SIZE            32

; Signature algorithm IDs (X.509)
%define SIG_UNKNOWN         0
%define SIG_RSA_SHA256      1
%define SIG_RSA_SHA384      2
%define SIG_ECDSA_SHA256    3
%define SIG_ECDSA_SHA384    4
%define SIG_RSA_PSS_256     5
%define SIG_RSA_PSS_384     6

; Public key types
%define PUB_UNKNOWN         0
%define PUB_RSA             1
%define PUB_EC_P256         2
%define PUB_EC_P384         3

; Parsed X509Cert struct (208 bytes)
%define XC_TBS_PTR          0
%define XC_TBS_LEN          8
%define XC_SIG_ALG          16          ; dword
%define XC_PUB_TYPE         20          ; dword
%define XC_SIG_PTR          24
%define XC_SIG_LEN          32
%define XC_ISSUER_PTR       40
%define XC_ISSUER_LEN       48
%define XC_NOT_BEFORE       56          ; int64 Unix sec
%define XC_NOT_AFTER        64          ; int64 Unix sec
%define XC_SUBJ_PTR         72
%define XC_SUBJ_LEN         80
%define XC_SPKI_PTR         88
%define XC_SPKI_LEN         96
%define XC_KEY_A_PTR        104         ; RSA n_ptr or EC uncompressed point ptr
%define XC_KEY_A_LEN        112         ; RSA n_len or EC point len
%define XC_KEY_B_PTR        120         ; RSA e_ptr
%define XC_KEY_B_LEN        128         ; RSA e_len
%define XC_SAN_PTR          136         ; SAN SEQUENCE content ptr
%define XC_SAN_LEN          144         ; SAN SEQUENCE content len
%define XC_CN_PTR           152         ; Subject CN ptr
%define XC_CN_LEN           160         ; Subject CN len
%define XC_IS_CA            168         ; dword: -1 absent, 0 false, 1 true
%define XC_SIZE             176

; Curve parameter struct (each field padded to 6 limbs = 48 bytes)
%define CRV_NLIMBS          0           ; qword (4 or 6)
%define CRV_P               8           ; 48 bytes
%define CRV_N               56          ; 48 bytes
%define CRV_B               104         ; 48 bytes
%define CRV_GX              152         ; 48 bytes
%define CRV_GY              200         ; 48 bytes

; ============================================================================
; Read-Only Data
; ============================================================================
section .rodata

; FIPS 180-4 SHA-384 Initial Hash Values H0..H7
align 8
sha384_iv:
    dq 0xcbbb9d5dc1059ed8, 0x629a292a367cd507
    dq 0x9159015a3070dd17, 0x152fecd8f70e5939
    dq 0x67332667ffc00b31, 0x8eb44a8768581511
    dq 0xdb0c2e0d64f98fa7, 0x47b5481dbefa4fa4

; FIPS 180-4 SHA-384/512 Round Constants K[0..79]
align 8
sha384_k:
    dq 0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc
    dq 0x3956c25bf348b538, 0x59f111f1b605d019, 0x923f82a4af194f9b, 0xab1c5ed5da6d8118
    dq 0xd807aa98a3030242, 0x12835b0145706fbe, 0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2
    dq 0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235, 0xc19bf174cf692694
    dq 0xe49b69c19ef14ad2, 0xefbe4786384f25e3, 0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65
    dq 0x2de92c6f592b0275, 0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5
    dq 0x983e5152ee66dfab, 0xa831c66d2db43210, 0xb00327c898fb213f, 0xbf597fc7beef0ee4
    dq 0xc6e00bf33da88fc2, 0xd5a79147930aa725, 0x06ca6351e003826f, 0x142929670a0e6e70
    dq 0x27b70a8546d22ffc, 0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed, 0x53380d139d95b3df
    dq 0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6, 0x92722c851482353b
    dq 0xa2bfe8a14cf10364, 0xa81a664bbc423001, 0xc24b8b70d0f89791, 0xc76c51a30654be30
    dq 0xd192e819d6ef5218, 0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8
    dq 0x19a4c116b8d2d0c8, 0x1e376c085141ab53, 0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8
    dq 0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb, 0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3
    dq 0x748f82ee5defb2fc, 0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec
    dq 0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915, 0xc67178f2e372532b
    dq 0xca273eceea26619c, 0xd186b8c721c0c207, 0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178
    dq 0x06f067aa72176fba, 0x0a637dc5a2c898a6, 0x113f9804bef90dae, 0x1b710b35131c471b
    dq 0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc, 0x431d67c49c100d4c
    dq 0x4cc5d4becb3e42b6, 0x597f299cfc657e2a, 0x5fcb6fab3ad6faec, 0x6c44198c4a475817

; NIST FIPS 186-4 P-256 (secp256r1) curve parameters (padded to 6 limbs)
align 8
curve_p256:
    dq 4
    ; p
    dq 0xffffffffffffffff, 0x00000000ffffffff, 0x0000000000000000, 0xffffffff00000001, 0, 0
    ; n
    dq 0xf3b9cac2fc632551, 0xbce6faada7179e84, 0xffffffffffffffff, 0xffffffff00000000, 0, 0
    ; b
    dq 0x3bce3c3e27d2604b, 0x651d06b0cc53b0f6, 0xb3ebbd55769886bc, 0x5ac635d8aa3a93e7, 0, 0
    ; Gx
    dq 0xf4a13945d898c296, 0x77037d812deb33a0, 0xf8bce6e563a440f2, 0x6b17d1f2e12c4247, 0, 0
    ; Gy
    dq 0xcbb6406837bf51f5, 0x2bce33576b315ece, 0x8ee7eb4a7c0f9e16, 0x4fe342e2fe1a7f9b, 0, 0

; NIST FIPS 186-4 P-384 (secp384r1) curve parameters (6 limbs)
align 8
curve_p384:
    dq 6
    ; p
    dq 0x00000000ffffffff, 0xffffffff00000000, 0xfffffffffffffffe, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff
    ; n
    dq 0xecec196accc52973, 0x581a0db248b0a77a, 0xc7634d81f4372ddf, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff
    ; b
    dq 0x2a85c8edd3ec2aef, 0xc656398d8a2ed19d, 0x0314088f5013875a, 0x181d9c6efe814112, 0x988e056be3f82d19, 0xb3312fa7e23ee7e4
    ; Gx
    dq 0x3a545e3872760ab7, 0x5502f25dbf55296c, 0x59f741e082542a38, 0x6e1d3b628ba79b98, 0x8eb1c71ef320ad74, 0xaa87ca22be8b0537
    ; Gy
    dq 0x7a431d7c90ea0e5f, 0x0a60b1ce1d7e819d, 0xe9da3113b5f0b8c0, 0xf8f41dbd289a147c, 0x5d9e98bf9292dc29, 0x3617de4a96262c6f

; DigestInfo DER prefixes (RFC 8017 Section 9.2)
pkcs1_prefix_sha256:
    db 0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01, 0x05, 0x00, 0x04, 0x20
pkcs1_prefix_sha384:
    db 0x30, 0x41, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x02, 0x05, 0x00, 0x04, 0x30

; DER-encoded OID value bytes
oid_rsa_sha256:     db 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0b  ; 1.2.840.113549.1.1.11 (9)
oid_rsa_sha384:     db 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0c  ; 1.2.840.113549.1.1.12 (9)
oid_rsa_pss:        db 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0a  ; 1.2.840.113549.1.1.10 (9)
oid_rsa_enc:        db 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01  ; 1.2.840.113549.1.1.1  (9)
oid_ecdsa_sha256:   db 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x02        ; 1.2.840.10045.4.3.2   (8)
oid_ecdsa_sha384:   db 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x03        ; 1.2.840.10045.4.3.3   (8)
oid_ec_pubkey:      db 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01              ; 1.2.840.10045.2.1     (7)
oid_prime256v1:     db 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07        ; 1.2.840.10045.3.1.7   (8)
oid_secp384r1:      db 0x2b, 0x81, 0x04, 0x00, 0x22                          ; 1.3.132.0.34          (5)
oid_sha256:         db 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01  ; 2.16.840.1.101.3.4.2.1 (9)
oid_sha384:         db 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x02  ; 2.16.840.1.101.3.4.2.2 (9)
oid_san:            db 0x55, 0x1d, 0x11                                      ; 2.5.29.17             (3)
oid_bc:             db 0x55, 0x1d, 0x13                                      ; 2.5.29.19             (3)
oid_cn:             db 0x55, 0x04, 0x03                                      ; 2.5.4.3               (3)

; System trust store path & PEM markers
ca_bundle_path:     db "/etc/ssl/certs/ca-certificates.crt", 0
pem_begin_cert:     db "-----BEGIN CERTIFICATE-----"
PEM_BEGIN_LEN       equ $ - pem_begin_cert
pem_end_cert:       db "-----END CERTIFICATE-----"
PEM_END_LEN         equ $ - pem_end_cert

; TLS 1.3 CertificateVerify context string (33 bytes) + NUL (1 byte)
tls13_cv_ctx:       db "TLS 1.3, server CertificateVerify", 0

; ============================================================================
; BSS State (Fail-Closed Default + Cached Trust Store)
; ============================================================================
section .bss
align 8
global g_tls_insecure
g_tls_insecure:     resd 1          ; 0 = FAIL CLOSED (default), 1 = --insecure
g_trust_loaded:     resd 1          ; 0 = not loaded, 1 = loaded
g_trust_count:      resd 1          ; number of root CAs indexed (0..256)
g_trust_pad:        resd 1
g_trust_der_arena:  resq 1          ; mmap'd DER arena pointer
g_trust_roots:      resb (MAX_TRUST_ROOTS * TR_SIZE)

; ============================================================================
; Code Section
; ============================================================================
section .text

global sha384_oneshot
global x509_load_trust_store
global x509_verify_chain
global x509_verify_tls_cert_verify

; ============================================================================
; SECTION 1: SHA-384 (FIPS 180-4) - Native 64-bit x86-64
; ============================================================================

; Internal: sha384_compress(rdi=state_q8, rsi=block128)
sha384_compress:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 648                ; W[80] (640B) + saved state_ptr (8B); 8+48+648 = 704 (16B aligned)
    mov [rsp + 640], rdi

    ; Load W[0..15] big-endian
    xor ecx, ecx
.load_w:
    mov rax, [rsi + rcx*8]
    bswap rax
    mov [rsp + rcx*8], rax
    inc ecx
    cmp ecx, 16
    jb .load_w

    ; Expand W[16..79]
.expand_w:
    ; s0 = ror(W[i-15],1) ^ ror(W[i-15],8) ^ shr(W[i-15],7)
    mov rax, [rsp + rcx*8 - 120]
    mov rdx, rax
    mov rbx, rax
    ror rax, 1
    ror rdx, 8
    shr rbx, 7
    xor rax, rdx
    xor rax, rbx

    ; s1 = ror(W[i-2],19) ^ ror(W[i-2],61) ^ shr(W[i-2],6)
    mov rdx, [rsp + rcx*8 - 16]
    mov rbx, rdx
    mov rbp, rdx
    ror rdx, 19
    ror rbx, 61
    shr rbp, 6
    xor rdx, rbx
    xor rdx, rbp

    add rax, [rsp + rcx*8 - 128]
    add rax, [rsp + rcx*8 - 56]
    add rax, rdx
    mov [rsp + rcx*8], rax
    inc ecx
    cmp ecx, 80
    jb .expand_w

    ; Working registers: r8=a, r9=b, r10=c, r11=d, r12=e, r13=f, r14=g, r15=h
    mov r8,  [rdi + 0]
    mov r9,  [rdi + 8]
    mov r10, [rdi + 16]
    mov r11, [rdi + 24]
    mov r12, [rdi + 32]
    mov r13, [rdi + 40]
    mov r14, [rdi + 48]
    mov r15, [rdi + 56]

    lea rbp, [rel sha384_k]
    xor ecx, ecx
.round:
    ; S1 = ror(e,14) ^ ror(e,18) ^ ror(e,41)
    mov rax, r12
    mov rdx, r12
    mov rbx, r12
    ror rax, 14
    ror rdx, 18
    ror rbx, 41
    xor rax, rdx
    xor rax, rbx

    ; ch = ((f ^ g) & e) ^ g
    mov rdx, r13
    xor rdx, r14
    and rdx, r12
    xor rdx, r14

    ; temp1 (rbx) = h + S1 + ch + K[i] + W[i]
    lea rbx, [r15 + rax]
    add rbx, rdx
    add rbx, [rbp + rcx*8]
    add rbx, [rsp + rcx*8]

    ; S0 = ror(a,28) ^ ror(a,34) ^ ror(a,39)
    mov rax, r8
    mov rdx, r8
    mov rsi, r8
    ror rax, 28
    ror rdx, 34
    ror rsi, 39
    xor rax, rdx
    xor rax, rsi

    ; maj = (a & b) | (c & (a | b))
    mov rdx, r8
    or  rdx, r9
    and rdx, r10
    mov rsi, r8
    and rsi, r9
    or  rdx, rsi

    ; temp2 (rax) = S0 + maj
    add rax, rdx

    mov r15, r14                ; h = g
    mov r14, r13                ; g = f
    mov r13, r12                ; f = e
    lea r12, [r11 + rbx]        ; e = d + temp1
    mov r11, r10                ; d = c
    mov r10, r9                 ; c = b
    mov r9,  r8                 ; b = a
    lea r8,  [rbx + rax]        ; a = temp1 + temp2

    inc ecx
    cmp ecx, 80
    jb .round

    mov rdi, [rsp + 640]
    add [rdi + 0],  r8
    add [rdi + 8],  r9
    add [rdi + 16], r10
    add [rdi + 24], r11
    add [rdi + 32], r12
    add [rdi + 40], r13
    add [rdi + 48], r14
    add [rdi + 56], r15

    add rsp, 648
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; sha384_oneshot(rdi=data, rsi=len, rdx=out48)
sha384_oneshot:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 208                ; [0..63] H[8], [64..191] blk[128], 8+40+208=256 (16B aligned)
    mov r12, rdi                ; data
    mov r13, rsi                ; remaining len
    mov r14, rsi                ; total len
    mov r15, rdx                ; out48

    ; Copy IV to H[0..7]
    mov rdi, rsp
    lea rsi, [rel sha384_iv]
    mov edx, 64
    call mem_copy

    ; Process full 128-byte blocks directly
.full:
    cmp r13, 128
    jb .tail
    mov rdi, rsp
    mov rsi, r12
    call sha384_compress
    add r12, 128
    sub r13, 128
    jmp .full

.tail:
    ; Zero 128-byte scratch block and copy remaining bytes
    lea rdi, [rsp + 64]
    mov esi, 128
    call mem_zero
    test r13, r13
    jz .put80
    lea rdi, [rsp + 64]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
.put80:
    mov byte [rsp + 64 + r13], 0x80
    inc r13
    cmp r13, 112
    jbe .put_len
    ; Overflow into second final block
    mov rdi, rsp
    lea rsi, [rsp + 64]
    call sha384_compress
    lea rdi, [rsp + 64]
    mov esi, 128
    call mem_zero
.put_len:
    ; 128-bit big-endian bit length at [blk + 112 .. 127]
    mov rax, r14
    shr rax, 61
    bswap rax
    mov [rsp + 64 + 112], rax
    mov rax, r14
    shl rax, 3
    bswap rax
    mov [rsp + 64 + 120], rax

    mov rdi, rsp
    lea rsi, [rsp + 64]
    call sha384_compress

    ; Serialize H[0..5] (48 bytes) big-endian
    xor ecx, ecx
.out_loop:
    mov rax, [rsp + rcx*8]
    bswap rax
    mov [r15 + rcx*8], rax
    inc ecx
    cmp ecx, 6
    jb .out_loop

    add rsp, 208
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; SECTION 2: Unified Multi-Limb Big-Integer & Montgomery Engine (<= 4096-bit)
; Little-endian array of uint64 limbs (1 <= n <= 64).
; ============================================================================

; bn_from_be(rdi=dst, rsi=src_be, rdx=src_len, rcx=n_limbs) -> rax (0 ok, -1 overflow)
bn_from_be:
    ; Strip leading zero bytes
.strip:
    test rdx, rdx
    jz .stripped
    cmp byte [rsi], 0
    jne .stripped
    inc rsi
    dec rdx
    jmp .strip
.stripped:
    mov rax, rcx
    shl rax, 3                  ; max_bytes = n_limbs * 8
    cmp rdx, rax
    ja .overflow
    ; Zero dst[0..n_limbs-1]
    push rdi
    push rsi
    push rdx
    mov r8, rcx
    xor eax, eax
.zloop:
    mov [rdi], rax
    add rdi, 8
    dec r8
    jnz .zloop
    pop rdx
    pop rsi
    pop rdi
    ; Copy big-endian bytes right-to-left into little-endian dst
    xor r8, r8                  ; k = 0
.cloop:
    cmp r8, rdx
    jae .ok
    mov rax, rdx
    sub rax, 1
    sub rax, r8
    mov al, [rsi + rax]
    mov [rdi + r8], al
    inc r8
    jmp .cloop
.ok:
    xor eax, eax
    ret
.overflow:
    mov rax, -1
    ret

; bn_to_be(rdi=dst_be, rsi=dst_len, rdx=src_limbs, rcx=n_limbs)
bn_to_be:
    push rdi
    push rsi
    push rdx
    push rcx
    ; Zero dst_be[0..dst_len-1]
    mov r8, rsi
    xor eax, eax
.zloop:
    test r8, r8
    jz .zdone
    mov [rdi], al
    inc rdi
    dec r8
    jmp .zloop
.zdone:
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    shl rcx, 3                  ; max_src_bytes
    mov r8, rsi
    cmp r8, rcx
    jbe .cnt_ok
    mov r8, rcx
.cnt_ok:
    xor r9, r9                  ; k = 0
.cloop:
    cmp r9, r8
    jae .done
    mov al, [rdx + r9]
    mov r10, rsi
    sub r10, 1
    sub r10, r9
    mov [rdi + r10], al
    inc r9
    jmp .cloop
.done:
    ret

; bn_cmp(rdi=a, rsi=b, rdx=n_limbs) -> rax (-1 if a<b, 0 if a==b, 1 if a>b)
bn_cmp:
    mov rcx, rdx
.loop:
    test rcx, rcx
    jz .eq
    dec rcx
    mov rax, [rdi + rcx*8]
    cmp rax, [rsi + rcx*8]
    ja .gt
    jb .lt
    jmp .loop
.eq:
    xor eax, eax
    ret
.gt:
    mov eax, 1
    ret
.lt:
    mov rax, -1
    ret

; bn_is_zero(rdi=a, rsi=n_limbs) -> rax (1 if zero, 0 if nonzero)
bn_is_zero:
    xor eax, eax
    xor ecx, ecx
.loop:
    cmp rcx, rsi
    jae .done
    or  rax, [rdi + rcx*8]
    inc rcx
    jmp .loop
.done:
    test rax, rax
    setz al
    movzx eax, al
    ret

; bn_sub_raw(rdi=out, rsi=a, rdx=b, rcx=n_limbs) -> rax (borrow 0 or 1)
bn_sub_raw:
    xor r8, r8
    clc
.loop:
    mov rax, [rsi + r8*8]
    sbb rax, [rdx + r8*8]
    mov [rdi + r8*8], rax
    inc r8
    dec rcx
    jnz .loop
    setc al
    movzx eax, al
    ret

; bn_add_mod(rdi=out, rsi=a, rdx=b, rcx=m, r8=n_limbs)
; Computes out = (a + b) mod m (inputs < m). Alias-safe.
bn_add_mod:
    push rbx
    push r12
    mov rbx, rcx                ; m
    mov r12, r8                 ; n
    xor r9, r9
    clc
.add_loop:
    mov rax, [rsi + r9*8]
    adc rax, [rdx + r9*8]
    mov [rdi + r9*8], rax
    inc r9
    dec r8
    jnz .add_loop
    setc r10b                   ; carry
    test r10b, r10b
    jnz .do_sub
    ; Compare out vs m
    mov r9, r12
.cmp_loop:
    dec r9
    mov rax, [rdi + r9*8]
    cmp rax, [rbx + r9*8]
    ja .do_sub
    jb .done
    test r9, r9
    jnz .cmp_loop
.do_sub:
    xor r9, r9
    mov r8, r12
    clc
.sub_loop:
    mov rax, [rdi + r9*8]
    sbb rax, [rbx + r9*8]
    mov [rdi + r9*8], rax
    inc r9
    dec r8
    jnz .sub_loop
.done:
    pop r12
    pop rbx
    ret

; bn_sub_mod(rdi=out, rsi=a, rdx=b, rcx=m, r8=n_limbs)
; Computes out = (a - b) mod m (inputs < m). Alias-safe.
bn_sub_mod:
    push rbx
    push r12
    mov rbx, rcx                ; m
    mov r12, r8                 ; n
    xor r9, r9
    clc
.sub_loop:
    mov rax, [rsi + r9*8]
    sbb rax, [rdx + r9*8]
    mov [rdi + r9*8], rax
    inc r9
    dec r8
    jnz .sub_loop
    jnc .done
    xor r9, r9
    mov r8, r12
    clc
.add_loop:
    mov rax, [rdi + r9*8]
    adc rax, [rbx + r9*8]
    mov [rdi + r9*8], rax
    inc r9
    dec r8
    jnz .add_loop
.done:
    pop r12
    pop rbx
    ret

; bn_mont_n0inv(rdi=m0) -> rax = -m0^{-1} mod 2^64 (m0 must be odd)
bn_mont_n0inv:
    mov rax, 1
    mov ecx, 6
.loop:
    mov rdx, rdi
    imul rdx, rax               ; m0 * x
    mov r8, 2
    sub r8, rdx                 ; 2 - m0 * x
    imul rax, r8                ; x = x * (2 - m0 * x)
    dec ecx
    jnz .loop
    neg rax
    ret

; bn_mont_mul(rdi=out, rsi=a, rdx=b, rcx=m, r8=n_limbs, r9=n0inv)
; CIOS Montgomery multiplication: out = a * b * R^{-1} mod m. Alias-safe.
bn_mont_mul:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: T[66] = 528 bytes + saved args (48 bytes) = 576 bytes; 8+48+576 = 632 -> 584B (640=16*40)
    sub rsp, 584
    ; [rsp + 0..527]  : T[0..65]
    ; [rsp + 528]     : out
    ; [rsp + 536]     : a
    ; [rsp + 544]     : b
    ; [rsp + 552]     : m
    ; [rsp + 560]     : n_limbs
    ; [rsp + 568]     : n0inv
    mov [rsp + 528], rdi
    mov [rsp + 536], rsi
    mov [rsp + 544], rdx
    mov [rsp + 552], rcx
    mov [rsp + 560], r8
    mov [rsp + 568], r9

    ; Zero T[0 .. n+1]
    lea rcx, [r8 + 2]
    xor eax, eax
    xor r10, r10
.zloop:
    mov [rsp + r10*8], rax
    inc r10
    dec rcx
    jnz .zloop

    xor r14, r14                ; i = 0
    mov r15, [rsp + 560]        ; n
.outer:
    cmp r14, r15
    jae .outer_done

    ; Step 1: T += a[i] * b[0..n-1]
    mov rax, [rsp + 536]
    mov r12, [rax + r14*8]      ; r12 = a[i]
    mov rbp, [rsp + 544]        ; rbp = b
    xor r13, r13                ; carry = 0
    xor rbx, rbx                ; j = 0
.mul_loop:
    mov rax, r12
    mul qword [rbp + rbx*8]     ; rdx:rax = a[i] * b[j]
    add rax, r13
    adc rdx, 0
    add rax, [rsp + rbx*8]
    adc rdx, 0
    mov [rsp + rbx*8], rax
    mov r13, rdx
    inc rbx
    cmp rbx, r15
    jb .mul_loop

    add [rsp + r15*8], r13
    adc qword [rsp + r15*8 + 8], 0

    ; Step 2: Montgomery reduction: u = T[0] * n0inv mod 2^64
    mov r12, [rsp + 0]
    imul r12, [rsp + 568]       ; r12 = u
    mov rbp, [rsp + 552]        ; rbp = m

    ; j = 0: (u * m[0] + T[0]) >> 64 -> carry
    mov rax, r12
    mul qword [rbp + 0]
    add rax, [rsp + 0]
    adc rdx, 0
    mov r13, rdx                ; carry

    mov rbx, 1                  ; j = 1
.red_loop:
    cmp rbx, r15
    jae .red_tail
    mov rax, r12
    mul qword [rbp + rbx*8]
    add rax, r13
    adc rdx, 0
    add rax, [rsp + rbx*8]
    adc rdx, 0
    mov [rsp + rbx*8 - 8], rax  ; T[j-1] = lo
    mov r13, rdx
    inc rbx
    jmp .red_loop

.red_tail:
    mov rax, [rsp + r15*8]
    add rax, r13
    mov [rsp + r15*8 - 8], rax  ; T[n-1] = T[n] + carry
    mov rax, [rsp + r15*8 + 8]
    adc rax, 0
    mov [rsp + r15*8], rax      ; T[n] = T[n+1] + cf
    mov qword [rsp + r15*8 + 8], 0

    inc r14
    jmp .outer

.outer_done:
    ; Conditional subtract m if T[n] != 0 or T[0..n-1] >= m
    mov rbp, [rsp + 552]        ; m
    cmp qword [rsp + r15*8], 0
    jne .do_sub
    mov rbx, r15
.cmp_loop:
    dec rbx
    mov rax, [rsp + rbx*8]
    cmp rax, [rbp + rbx*8]
    ja .do_sub
    jb .copy_out
    test rbx, rbx
    jnz .cmp_loop
.do_sub:
    xor rbx, rbx
    mov rcx, r15
    clc
.sub_loop:
    mov rax, [rsp + rbx*8]
    sbb rax, [rbp + rbx*8]
    mov [rsp + rbx*8], rax
    inc rbx
    dec rcx
    jnz .sub_loop

.copy_out:
    mov rdi, [rsp + 528]
    xor rbx, rbx
.cloop:
    mov rax, [rsp + rbx*8]
    mov [rdi + rbx*8], rax
    inc rbx
    cmp rbx, r15
    jb .cloop

    add rsp, 584
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; bn_mont_r2(rdi=out_r2, rsi=m, rdx=n_limbs)
; Computes R^2 mod m = 2^(128*n_limbs) mod m via modular doubling.
bn_mont_r2:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; out
    mov r12, rsi                ; m
    mov r13, rdx                ; n

    ; out = 1
    xor eax, eax
    xor ecx, ecx
.zloop:
    mov [rbx + rcx*8], rax
    inc rcx
    cmp rcx, r13
    jb .zloop
    mov qword [rbx], 1

    ; Double 128 * n times mod m
    mov r14, r13
    shl r14, 7                  ; 128 * n
.dbl_loop:
    ; Shift left 1 bit
    xor ecx, ecx
    mov rdx, r13
    clc
.shl_loop:
    rcl qword [rbx + rcx*8], 1
    inc rcx
    dec rdx
    jnz .shl_loop
    jc .sub_m
    ; Compare out vs m
    mov rcx, r13
.cmp_loop:
    dec rcx
    mov rax, [rbx + rcx*8]
    cmp rax, [r12 + rcx*8]
    ja .sub_m
    jb .next
    test rcx, rcx
    jnz .cmp_loop
.sub_m:
    xor ecx, ecx
    mov rdx, r13
    clc
.sub_loop:
    mov rax, [rbx + rcx*8]
    sbb rax, [r12 + rcx*8]
    mov [rbx + rcx*8], rax
    inc rcx
    dec rdx
    jnz .sub_loop
.next:
    dec r14
    jnz .dbl_loop

    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; bn_mont_exp(rdi=out, rsi=base, rdx=exp, rcx=exp_limbs, r8=m, r9=n_limbs)
; Computes out = base^exp mod m (base < m, m odd). Alias-safe.
bn_mont_exp:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: r2[512] + base_m[512] + acc[512] + one[512] + locals(56) = 2104B (8+48+2104=2160=16*135)
    sub rsp, 2104
    ; [rsp + 0..511]    : r2
    ; [rsp + 512..1023] : base_m
    ; [rsp + 1024..1535]: acc
    ; [rsp + 1536..2047]: one
    ; [rsp + 2048]      : out
    ; [rsp + 2056]      : exp
    ; [rsp + 2064]      : exp_limbs
    ; [rsp + 2072]      : m
    ; [rsp + 2080]      : n_limbs
    ; [rsp + 2088]      : n0inv
    mov [rsp + 2048], rdi
    mov [rsp + 2056], rdx
    mov [rsp + 2064], rcx
    mov [rsp + 2072], r8
    mov [rsp + 2080], r9
    mov r12, rsi                ; base
    mov r13, r8                 ; m
    mov r14, r9                 ; n

    ; n0inv = bn_mont_n0inv(m[0])
    mov rdi, [r13]
    call bn_mont_n0inv
    mov r15, rax
    mov [rsp + 2088], r15

    ; r2 = bn_mont_r2(r2, m, n)
    mov rdi, rsp
    mov rsi, r13
    mov rdx, r14
    call bn_mont_r2

    ; one = {1, 0, ...}
    lea rdi, [rsp + 1536]
    mov rsi, r14
    shl rsi, 3
    call mem_zero
    mov qword [rsp + 1536], 1

    ; base_m = mont_mul(base, r2)
    lea rdi, [rsp + 512]
    mov rsi, r12
    mov rdx, rsp
    mov rcx, r13
    mov r8,  r14
    mov r9,  r15
    call bn_mont_mul

    ; acc = mont_mul(one, r2)
    lea rdi, [rsp + 1024]
    lea rsi, [rsp + 1536]
    mov rdx, rsp
    mov rcx, r13
    mov r8,  r14
    mov r9,  r15
    call bn_mont_mul

    ; Find highest set bit in exp[0..exp_limbs-1]
    mov rbx, [rsp + 2064]       ; limb idx
    mov rbp, [rsp + 2056]       ; exp
.find_top_limb:
    test rbx, rbx
    jz .exp_zero
    dec rbx
    mov rax, [rbp + rbx*8]
    test rax, rax
    jz .find_top_limb

    bsr r12, rax                ; highest bit in limb rbx (0..63)
    ; Binary square-and-multiply from (rbx, r12) down to (0, 0)
.bit_loop:
    ; acc = mont_mul(acc, acc)
    lea rdi, [rsp + 1024]
    lea rsi, [rsp + 1024]
    lea rdx, [rsp + 1024]
    mov rcx, r13
    mov r8,  r14
    mov r9,  r15
    call bn_mont_mul

    ; Test bit r12 of exp[rbx]
    mov rax, [rbp + rbx*8]
    bt  rax, r12
    jnc .next_bit

    ; acc = mont_mul(acc, base_m)
    lea rdi, [rsp + 1024]
    lea rsi, [rsp + 1024]
    lea rdx, [rsp + 512]
    mov rcx, r13
    mov r8,  r14
    mov r9,  r15
    call bn_mont_mul

.next_bit:
    dec r12
    jns .bit_loop
    mov r12, 63
    dec rbx
    jns .bit_loop

.exp_zero:
    ; Convert out of Montgomery form: out = mont_mul(acc, one)
    mov rdi, [rsp + 2048]
    lea rsi, [rsp + 1024]
    lea rdx, [rsp + 1536]
    mov rcx, r13
    mov r8,  r14
    mov r9,  r15
    call bn_mont_mul

    add rsp, 2104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; SECTION 3: Elliptic Curve P-256 & P-384 (Jacobian Montgomery) & ECDSA Verify
; Jacobian point layout: 144 bytes = X[48] || Y[48] || Z[48] (each <= 6 limbs)
; ============================================================================

; Internal: ec_double(rdi=out_pt, rsi=in_pt, rdx=p, rcx=n_limbs, r8=n0inv)
; Computes 2*P in Jacobian Montgomery form for y^2 = x^3 - 3x + b (mod p).
ec_double:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: 9 temporaries * 48B = 432B + locals (32B) = 464B + 8B align = 472B (8+48+472=528=16*33)
    sub rsp, 472
    ; [rsp + 0]   : delta  (Z^2)
    ; [rsp + 48]  : gamma  (Y^2)
    ; [rsp + 96]  : beta   (X * gamma)
    ; [rsp + 144] : alpha  (3*(X-delta)*(X+delta))
    ; [rsp + 192] : t1
    ; [rsp + 240] : t2
    ; [rsp + 288] : x3
    ; [rsp + 336] : y3
    ; [rsp + 384] : z3
    ; [rsp + 432] : out_pt
    mov [rsp + 432], rdi
    mov rbp, rsi                ; in_pt (X=+0, Y=+48, Z=+96)
    mov r12, rdx                ; p
    mov r13, rcx                ; n_limbs
    mov r14, r8                 ; n0inv

    ; If Z == 0 or Y == 0 -> return infinity (0, 0, 0)
    lea rdi, [rbp + 96]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jnz .ret_inf
    lea rdi, [rbp + 48]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jnz .ret_inf

    ; delta = Z^2
    lea rdi, [rsp + 0]
    lea rsi, [rbp + 96]
    lea rdx, [rbp + 96]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    ; gamma = Y^2
    lea rdi, [rsp + 48]
    lea rsi, [rbp + 48]
    lea rdx, [rbp + 48]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    ; beta = X * gamma
    lea rdi, [rsp + 96]
    lea rsi, [rbp + 0]
    lea rdx, [rsp + 48]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    ; t1 = X - delta; t2 = X + delta; alpha = 3 * t1 * t2
    lea rdi, [rsp + 192]
    lea rsi, [rbp + 0]
    lea rdx, [rsp + 0]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod

    lea rdi, [rsp + 240]
    lea rsi, [rbp + 0]
    lea rdx, [rsp + 0]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod

    lea rdi, [rsp + 144]
    lea rsi, [rsp + 192]
    lea rdx, [rsp + 240]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul            ; alpha = t1 * t2

    lea rdi, [rsp + 192]
    lea rsi, [rsp + 144]
    lea rdx, [rsp + 144]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod             ; t1 = 2 * alpha

    lea rdi, [rsp + 144]
    lea rsi, [rsp + 192]
    lea rdx, [rsp + 144]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod             ; alpha = 3 * (X - delta) * (X + delta)

    ; t1 = 4 * beta, t2 = 8 * beta
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 96]
    lea rdx, [rsp + 96]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod             ; 2*beta
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 192]
    lea rdx, [rsp + 192]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod             ; t1 = 4*beta
    lea rdi, [rsp + 240]
    lea rsi, [rsp + 192]
    lea rdx, [rsp + 192]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod             ; t2 = 8*beta

    ; x3 = alpha^2 - 8*beta
    lea rdi, [rsp + 288]
    lea rsi, [rsp + 144]
    lea rdx, [rsp + 144]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul
    lea rdi, [rsp + 288]
    lea rsi, [rsp + 288]
    lea rdx, [rsp + 240]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod

    ; z3 = 2 * Y * Z
    lea rdi, [rsp + 384]
    lea rsi, [rbp + 48]
    lea rdx, [rbp + 96]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul
    lea rdi, [rsp + 384]
    lea rsi, [rsp + 384]
    lea rdx, [rsp + 384]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod

    ; y3 = alpha * (4*beta - x3) - 8 * gamma^2
    ; t1 currently holds 4*beta
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 192]
    lea rdx, [rsp + 288]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod             ; t1 = 4*beta - x3

    lea rdi, [rsp + 336]
    lea rsi, [rsp + 144]
    lea rdx, [rsp + 192]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul            ; y3 = alpha * (4*beta - x3)

    lea rdi, [rsp + 240]
    lea rsi, [rsp + 48]
    lea rdx, [rsp + 48]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul            ; t2 = gamma^2
    ; 8 * gamma^2 (3 doublings)
    mov ebx, 3
.mul8:
    lea rdi, [rsp + 240]
    lea rsi, [rsp + 240]
    lea rdx, [rsp + 240]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod
    dec ebx
    jnz .mul8

    lea rdi, [rsp + 336]
    lea rsi, [rsp + 336]
    lea rdx, [rsp + 240]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod

    ; Copy (x3, y3, z3) to out_pt
    mov rdi, [rsp + 432]
    lea rsi, [rsp + 288]
    mov edx, 144
    call mem_copy
    jmp .done

.ret_inf:
    mov rdi, [rsp + 432]
    mov esi, 144
    call mem_zero
.done:
    add rsp, 472
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: ec_add(rdi=out_pt, rsi=P, rdx=Q, rcx=p, r8=n_limbs, r9=n0inv)
; Computes P + Q in Jacobian Montgomery form. Alias-safe.
ec_add:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: 15 temporaries * 48B = 720B + 32B locals = 752B -> 760B (8+48+760=816=16*51)
    sub rsp, 760
    ; [0]   Z1Z1    [48]  Z2Z2    [96]  U1     [144] U2
    ; [192] S1      [240] S2      [288] H      [336] R
    ; [384] H2      [432] H3      [480] U1H2   [528] t1
    ; [576] x3      [624] y3      [672] z3
    ; [720] out_pt  [728] P       [736] Q
    mov [rsp + 720], rdi
    mov [rsp + 728], rsi
    mov [rsp + 736], rdx
    mov r12, rcx                ; p
    mov r13, r8                 ; n_limbs
    mov r14, r9                 ; n0inv

    ; If P.Z == 0 -> return Q
    lea rdi, [rsi + 96]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jz .chk_q_inf
    mov rdi, [rsp + 720]
    mov rsi, [rsp + 736]
    mov edx, 144
    call mem_copy
    jmp .done

.chk_q_inf:
    mov rdi, [rsp + 736]
    add rdi, 96
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jz .both_valid
    mov rdi, [rsp + 720]
    mov rsi, [rsp + 728]
    mov edx, 144
    call mem_copy
    jmp .done

.both_valid:
    mov rbx, [rsp + 728]        ; P
    mov rbp, [rsp + 736]        ; Q

    ; Z1Z1 = Z1^2, Z2Z2 = Z2^2
    lea rdi, [rsp + 0]
    lea rsi, [rbx + 96]
    lea rdx, [rbx + 96]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    lea rdi, [rsp + 48]
    lea rsi, [rbp + 96]
    lea rdx, [rbp + 96]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    ; U1 = X1 * Z2Z2, U2 = X2 * Z1Z1
    lea rdi, [rsp + 96]
    lea rsi, [rbx + 0]
    lea rdx, [rsp + 48]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    lea rdi, [rsp + 144]
    lea rsi, [rbp + 0]
    lea rdx, [rsp + 0]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    ; S1 = Y1 * Z2 * Z2Z2, S2 = Y2 * Z1 * Z1Z1
    lea rdi, [rsp + 528]
    lea rsi, [rbp + 96]
    lea rdx, [rsp + 48]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul            ; t1 = Z2^3
    lea rdi, [rsp + 192]
    lea rsi, [rbx + 48]
    lea rdx, [rsp + 528]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul            ; S1

    lea rdi, [rsp + 528]
    lea rsi, [rbx + 96]
    lea rdx, [rsp + 0]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul            ; t1 = Z1^3
    lea rdi, [rsp + 240]
    lea rsi, [rbp + 48]
    lea rdx, [rsp + 528]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul            ; S2

    ; H = U2 - U1, R = S2 - S1
    lea rdi, [rsp + 288]
    lea rsi, [rsp + 144]
    lea rdx, [rsp + 96]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod

    lea rdi, [rsp + 336]
    lea rsi, [rsp + 240]
    lea rdx, [rsp + 192]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod

    ; Check H == 0
    lea rdi, [rsp + 288]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jz .general_add
    ; H == 0: if R == 0 -> double P; else -> infinity
    lea rdi, [rsp + 336]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jz .ret_inf
    mov rdi, [rsp + 720]
    mov rsi, rbx
    mov rdx, r12
    mov rcx, r13
    mov r8,  r14
    call ec_double
    jmp .done

.ret_inf:
    mov rdi, [rsp + 720]
    mov esi, 144
    call mem_zero
    jmp .done

.general_add:
    ; H2 = H^2, H3 = H * H2, U1H2 = U1 * H2
    lea rdi, [rsp + 384]
    lea rsi, [rsp + 288]
    lea rdx, [rsp + 288]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    lea rdi, [rsp + 432]
    lea rsi, [rsp + 288]
    lea rdx, [rsp + 384]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    lea rdi, [rsp + 480]
    lea rsi, [rsp + 96]
    lea rdx, [rsp + 384]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    ; x3 = R^2 - H3 - 2*U1H2
    lea rdi, [rsp + 576]
    lea rsi, [rsp + 336]
    lea rdx, [rsp + 336]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul
    lea rdi, [rsp + 576]
    lea rsi, [rsp + 576]
    lea rdx, [rsp + 432]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod
    lea rdi, [rsp + 528]
    lea rsi, [rsp + 480]
    lea rdx, [rsp + 480]
    mov rcx, r12
    mov r8,  r13
    call bn_add_mod             ; t1 = 2*U1H2
    lea rdi, [rsp + 576]
    lea rsi, [rsp + 576]
    lea rdx, [rsp + 528]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod

    ; y3 = R * (U1H2 - x3) - S1 * H3
    lea rdi, [rsp + 528]
    lea rsi, [rsp + 480]
    lea rdx, [rsp + 576]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod
    lea rdi, [rsp + 624]
    lea rsi, [rsp + 336]
    lea rdx, [rsp + 528]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    lea rdi, [rsp + 528]
    lea rsi, [rsp + 192]
    lea rdx, [rsp + 432]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul
    lea rdi, [rsp + 624]
    lea rsi, [rsp + 624]
    lea rdx, [rsp + 528]
    mov rcx, r12
    mov r8,  r13
    call bn_sub_mod

    ; z3 = H * Z1 * Z2
    lea rdi, [rsp + 528]
    lea rsi, [rbx + 96]
    lea rdx, [rbp + 96]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul
    lea rdi, [rsp + 672]
    lea rsi, [rsp + 288]
    lea rdx, [rsp + 528]
    mov rcx, r12
    mov r8,  r13
    mov r9,  r14
    call bn_mont_mul

    mov rdi, [rsp + 720]
    lea rsi, [rsp + 576]
    mov edx, 144
    call mem_copy

.done:
    add rsp, 760
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: ecdsa_verify(rdi=curve, rsi=pub_pt_uncomp, rdx=hash_be, rcx=hash_len, r8=r_be, r9=r_len, [rbp+16]=s_be, [rbp+24]=s_len) -> rax (0 valid, -1 invalid)
ecdsa_verify:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Frame: 1288B (8+48+1288=1344=16*84)
    sub rsp, 1288
    ; [0..47]    : r_bn
    ; [48..95]   : s_bn
    ; [96..143]  : z_bn
    ; [144..191] : w_bn
    ; [192..239] : u1_bn
    ; [240..287] : u2_bn
    ; [288..335] : r2_tmp
    ; [336..383] : tmp1 (exp / qx / x_aff)
    ; [384..431] : tmp2 (qy / z_inv)
    ; [432..479] : tmp3 (one / lhs)
    ; [480..527] : tmp4 (rhs)
    ; [528..671] : pt_G  (144B)
    ; [672..815] : pt_Q  (144B)
    ; [816..959] : pt_GQ (144B)
    ; [960..1103]: pt_R  (144B)
    ; [1104]     : curve
    ; [1112]     : n_limbs
    ; [1120]     : pub_pt
    ; [1128]     : hash_be
    ; [1136]     : hash_len
    ; [1144]     : n0inv_p
    ; [1152]     : n0inv_n
    ; [1160]     : bit_idx
    ; [1168]     : limb_idx

    mov [rsp + 1104], rdi
    mov rax, [rdi + CRV_NLIMBS]
    mov [rsp + 1112], rax       ; n_limbs (4 or 6)
    mov [rsp + 1120], rsi       ; pub_pt (04 || X || Y)
    mov [rsp + 1128], rdx       ; hash_be
    mov [rsp + 1136], rcx       ; hash_len
    mov r12, rdi                ; curve
    mov r13, rax                ; n_limbs

    ; 1. Parse r and s, verify 1 <= r < n and 1 <= s < n
    lea rdi, [rsp + 0]
    mov rsi, r8
    mov rdx, r9
    mov rcx, r13
    call bn_from_be
    test rax, rax
    jnz .fail
    lea rdi, [rsp + 48]
    mov rsi, [rbp + 16]         ; s_be
    mov rdx, [rbp + 24]         ; s_len
    mov rcx, r13
    call bn_from_be
    test rax, rax
    jnz .fail

    lea rdi, [rsp + 0]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jnz .fail
    lea rdi, [rsp + 48]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jnz .fail

    lea rdi, [rsp + 0]
    lea rsi, [r12 + CRV_N]
    mov rdx, r13
    call bn_cmp
    cmp rax, 0
    jge .fail
    lea rdi, [rsp + 48]
    lea rsi, [r12 + CRV_N]
    mov rdx, r13
    call bn_cmp
    cmp rax, 0
    jge .fail

    ; 2. Parse Qx, Qy from uncompressed point 04 || X || Y
    mov rbx, [rsp + 1120]
    cmp byte [rbx], 0x04
    jne .fail
    mov r14, r13
    shl r14, 3                  ; coord_len = n_limbs * 8 (32 or 48)

    lea rdi, [rsp + 336]        ; qx
    lea rsi, [rbx + 1]
    mov rdx, r14
    mov rcx, r13
    call bn_from_be
    test rax, rax
    jnz .fail

    lea rdi, [rsp + 384]        ; qy
    lea rsi, [rbx + 1 + r14]
    mov rdx, r14
    mov rcx, r13
    call bn_from_be
    test rax, rax
    jnz .fail

    ; Verify Qx < p and Qy < p
    lea rdi, [rsp + 336]
    lea rsi, [r12 + CRV_P]
    mov rdx, r13
    call bn_cmp
    cmp rax, 0
    jge .fail
    lea rdi, [rsp + 384]
    lea rsi, [r12 + CRV_P]
    mov rdx, r13
    call bn_cmp
    cmp rax, 0
    jge .fail

    ; 3. Compute z from hash_be (take leftmost min(hash_len, coord_len) bytes)
    mov rdx, [rsp + 1136]
    cmp rdx, r14
    jbe .zlen_ok
    mov rdx, r14
.zlen_ok:
    lea rdi, [rsp + 96]
    mov rsi, [rsp + 1128]
    mov rcx, r13
    call bn_from_be
    test rax, rax
    jnz .fail
    ; Reduce z mod n if z >= n
    lea rdi, [rsp + 96]
    lea rsi, [r12 + CRV_N]
    mov rdx, r13
    call bn_cmp
    cmp rax, 0
    jl .z_reduced
    lea rdi, [rsp + 96]
    lea rsi, [rsp + 96]
    lea rdx, [r12 + CRV_N]
    mov rcx, r13
    call bn_sub_raw
.z_reduced:

    ; 4. Compute w = s^{-1} mod n = s^(n-2) mod n
    ; Copy n to tmp3 ([rsp+432]) and subtract 2
    lea rdi, [rsp + 432]
    lea rsi, [r12 + CRV_N]
    mov edx, 48
    call mem_copy
    sub qword [rsp + 432], 2

    lea rdi, [rsp + 144]        ; w
    lea rsi, [rsp + 48]         ; s
    lea rdx, [rsp + 432]        ; n - 2
    mov rcx, r13
    lea r8,  [r12 + CRV_N]
    mov r9,  r13
    call bn_mont_exp

    ; 5. u1 = z * w mod n, u2 = r * w mod n
    mov rdi, [r12 + CRV_N]
    call bn_mont_n0inv
    mov r15, rax                ; n0inv_n
    lea rdi, [rsp + 288]        ; r2_n
    lea rsi, [r12 + CRV_N]
    mov rdx, r13
    call bn_mont_r2

    ; w_m (in tmp3) = mont_mul(w, r2_n)
    lea rdi, [rsp + 432]
    lea rsi, [rsp + 144]
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_N]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; u1 = mont_mul(z, w_m) = z * w mod n
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 96]
    lea rdx, [rsp + 432]
    lea rcx, [r12 + CRV_N]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; u2 = mont_mul(r, w_m) = r * w mod n
    lea rdi, [rsp + 240]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 432]
    lea rcx, [r12 + CRV_N]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; 6. Prepare Montgomery constants mod p
    mov rdi, [r12 + CRV_P]
    call bn_mont_n0inv
    mov r15, rax                ; n0inv_p
    mov [rsp + 1144], r15
    lea rdi, [rsp + 288]        ; r2_p
    lea rsi, [r12 + CRV_P]
    mov rdx, r13
    call bn_mont_r2

    ; one = {1, 0...} at tmp3 ([rsp+432])
    lea rdi, [rsp + 432]
    mov esi, 48
    call mem_zero
    mov qword [rsp + 432], 1

    ; Convert G = (Gx, Gy, 1) and Q = (Qx, Qy, 1) to Montgomery form mod p
    lea rdi, [rsp + 528]
    mov esi, 144
    call mem_zero
    lea rdi, [rsp + 672]
    mov esi, 144
    call mem_zero

    ; G.X_m, G.Y_m, G.Z_m
    lea rdi, [rsp + 528]
    lea rsi, [r12 + CRV_GX]
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    lea rdi, [rsp + 528 + 48]
    lea rsi, [r12 + CRV_GY]
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    lea rdi, [rsp + 528 + 96]
    lea rsi, [rsp + 432]        ; one
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; Q.X_m, Q.Y_m, Q.Z_m (copy G.Z_m to Q.Z_m)
    lea rdi, [rsp + 672]
    lea rsi, [rsp + 336]        ; qx
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    lea rdi, [rsp + 672 + 48]
    lea rsi, [rsp + 384]        ; qy
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    lea rdi, [rsp + 672 + 96]
    lea rsi, [rsp + 528 + 96]
    mov edx, 48
    call mem_copy

    ; Verify Q is on curve in Montgomery form: Qy_m^2 == Qx_m^3 - 3*Qx_m + b_m
    ; tmp3 = Qy_m^2
    lea rdi, [rsp + 432]
    lea rsi, [rsp + 672 + 48]
    lea rdx, [rsp + 672 + 48]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul
    ; tmp4 = Qx_m^2 * Qx_m
    lea rdi, [rsp + 480]
    lea rsi, [rsp + 672]
    lea rdx, [rsp + 672]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul
    lea rdi, [rsp + 480]
    lea rsi, [rsp + 480]
    lea rdx, [rsp + 672]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul
    ; tmp4 -= 3 * Qx_m
    mov ebx, 3
.sub3x:
    lea rdi, [rsp + 480]
    lea rsi, [rsp + 480]
    lea rdx, [rsp + 672]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    call bn_sub_mod
    dec ebx
    jnz .sub3x
    ; tmp1 = b_m = mont_mul(b, r2_p)
    lea rdi, [rsp + 336]
    lea rsi, [r12 + CRV_B]
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul
    ; tmp4 += b_m
    lea rdi, [rsp + 480]
    lea rsi, [rsp + 480]
    lea rdx, [rsp + 336]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    call bn_add_mod
    ; Compare tmp3 == tmp4
    lea rdi, [rsp + 432]
    lea rsi, [rsp + 480]
    mov rdx, r13
    call bn_cmp
    test rax, rax
    jnz .fail

    ; 7. Precompute pt_GQ = G + Q
    lea rdi, [rsp + 816]
    lea rsi, [rsp + 528]
    lea rdx, [rsp + 672]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call ec_add

    ; Initialize pt_R = infinity
    lea rdi, [rsp + 960]
    mov esi, 144
    call mem_zero

    ; Shamir's trick: loop limb from n_limbs-1 down to 0, bit 63 down to 0
    lea rax, [r13 - 1]
    mov [rsp + 1168], rax       ; limb_idx
.shamir_limb:
    mov qword [rsp + 1160], 63  ; bit_idx
.shamir_bit:
    ; R = 2 * R
    lea rdi, [rsp + 960]
    lea rsi, [rsp + 960]
    lea rdx, [r12 + CRV_P]
    mov rcx, r13
    mov r8,  r15
    call ec_double

    mov rbx, [rsp + 1168]       ; limb_idx
    mov rcx, [rsp + 1160]       ; bit_idx
    xor eax, eax
    mov rdx, [rsp + 192 + rbx*8] ; u1[limb]
    bt  rdx, rcx
    adc eax, eax                ; bit 0 = b1
    mov rdx, [rsp + 240 + rbx*8] ; u2[limb]
    bt  rdx, rcx
    adc eax, eax                ; eax = (b1 << 1) | b2

    test eax, eax
    jz .shamir_next
    cmp eax, 2
    je .add_g
    cmp eax, 1
    je .add_q
    lea rdx, [rsp + 816]        ; GQ
    jmp .do_ec_add
.add_g:
    lea rdx, [rsp + 528]        ; G
    jmp .do_ec_add
.add_q:
    lea rdx, [rsp + 672]        ; Q
.do_ec_add:
    lea rdi, [rsp + 960]
    lea rsi, [rsp + 960]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call ec_add

.shamir_next:
    dec qword [rsp + 1160]
    jns .shamir_bit
    dec qword [rsp + 1168]
    jns .shamir_limb

    ; 8. Reject if R == infinity (R.Z == 0)
    lea rdi, [rsp + 960 + 96]
    mov rsi, r13
    call bn_is_zero
    test eax, eax
    jnz .fail

    ; 9. Convert R.X to affine x = (R.X_m * Z_a^{-2}) * R^{-1} mod p
    ; one = {1, 0...} at tmp3 ([rsp+432])
    lea rdi, [rsp + 432]
    mov esi, 48
    call mem_zero
    mov qword [rsp + 432], 1

    ; Z_a (tmp1) = mont_mul(R.Z, one)
    lea rdi, [rsp + 336]
    lea rsi, [rsp + 960 + 96]
    lea rdx, [rsp + 432]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; p - 2 at tmp4 ([rsp+480])
    lea rdi, [rsp + 480]
    lea rsi, [r12 + CRV_P]
    mov edx, 48
    call mem_copy
    sub qword [rsp + 480], 2

    ; Z_inv (tmp2) = Z_a^(p-2) mod p
    lea rdi, [rsp + 384]
    lea rsi, [rsp + 336]
    lea rdx, [rsp + 480]
    mov rcx, r13
    lea r8,  [r12 + CRV_P]
    mov r9,  r13
    call bn_mont_exp

    ; Z_inv_m (tmp3) = mont_mul(Z_inv, r2_p)
    lea rdi, [rsp + 432]
    lea rsi, [rsp + 384]
    lea rdx, [rsp + 288]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; Z_inv2 (tmp4) = mont_mul(Z_inv, Z_inv_m) = Z_a^{-2} mod p
    lea rdi, [rsp + 480]
    lea rsi, [rsp + 384]
    lea rdx, [rsp + 432]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; x_aff (tmp1) = mont_mul(R.X, Z_inv2) = X_a / Z_a^2 mod p
    lea rdi, [rsp + 336]
    lea rsi, [rsp + 960]
    lea rdx, [rsp + 480]
    lea rcx, [r12 + CRV_P]
    mov r8,  r13
    mov r9,  r15
    call bn_mont_mul

    ; Reduce x_aff mod n
    lea rdi, [rsp + 336]
    lea rsi, [r12 + CRV_N]
    mov rdx, r13
    call bn_cmp
    cmp rax, 0
    jl .x_reduced
    lea rdi, [rsp + 336]
    lea rsi, [rsp + 336]
    lea rdx, [r12 + CRV_N]
    mov rcx, r13
    call bn_sub_raw
.x_reduced:

    ; Verify x_aff == r
    lea rdi, [rsp + 336]
    lea rsi, [rsp + 0]
    mov rdx, r13
    call bn_cmp
    test rax, rax
    jnz .fail

    xor eax, eax
    jmp .ret
.fail:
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

; ============================================================================
; SECTION 4: RSA PKCS#1 v1.5 & RSA-PSS Verification (up to 4096-bit)
; ============================================================================

; Internal: rsa_raw_pub_op(rdi=n_be, rsi=n_len, rdx=e_be, rcx=e_len, r8=sig_be, r9=sig_len, [rbp+16]=em_out, [rbp+24]=out_k_ptr) -> rax (0 ok, -1 err)
; Strips leading zeros from n, checks odd modulus 128..512 bytes, computes em = sig^e mod n as k-byte big-endian.
rsa_raw_pub_op:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: n_bn[512] + e_bn[512] + s_bn[512] + out_bn[512] = 2048B + 8B align = 2056B (8+48+2056=2112=16*132)
    sub rsp, 2056
    ; Strip leading zero bytes from modulus n
.strip_n:
    test rsi, rsi
    jz .fail
    cmp byte [rdi], 0
    jne .n_stripped
    inc rdi
    dec rsi
    jmp .strip_n
.n_stripped:
    ; Modulus must be 128..512 bytes (1024..4096 bits) and odd
    cmp rsi, 128
    jb .fail
    cmp rsi, 512
    ja .fail
    test byte [rdi + rsi - 1], 1
    jz .fail

    mov r12, rsi                ; k = n_len (bytes)
    lea r13, [r12 + 7]
    shr r13, 3                  ; n_limbs = (k + 7) / 8

    ; Check sig_len == k
    cmp r9, r12
    jne .fail

    ; Strip leading zero bytes from e
.strip_e:
    test rcx, rcx
    jz .fail
    cmp byte [rdx], 0
    jne .e_stripped
    inc rdx
    dec rcx
    jmp .strip_e
.e_stripped:
    cmp rcx, 512
    ja .fail
    lea r14, [rcx + 7]
    shr r14, 3                  ; e_limbs

    ; Save args across bn_from_be calls
    mov r10, rdi                ; stripped n_be
    mov rbx, rdx                ; stripped e_be
    mov r15, rcx                ; stripped e_len
    push r8                     ; sig_be
    push r9                     ; sig_len

    ; n_bn at [rsp + 16 + 0]
    lea rdi, [rsp + 16 + 0]
    mov rsi, r10
    mov rdx, r12
    mov rcx, r13
    call bn_from_be
    test rax, rax
    jnz .fail_pop2

    ; e_bn at [rsp + 16 + 512]
    lea rdi, [rsp + 16 + 512]
    mov rsi, rbx
    mov rdx, r15
    mov rcx, r14
    call bn_from_be
    test rax, rax
    jnz .fail_pop2

    ; s_bn at [rsp + 16 + 1024]
    pop rdx                     ; sig_len
    pop rsi                     ; sig_be
    lea rdi, [rsp + 1024]
    mov rcx, r13
    call bn_from_be
    test rax, rax
    jnz .fail

    ; Verify sig < n
    lea rdi, [rsp + 1024]
    lea rsi, [rsp + 0]
    mov rdx, r13
    call bn_cmp
    cmp rax, 0
    jge .fail

    ; out_bn = s_bn ^ e_bn mod n_bn
    lea rdi, [rsp + 1536]
    lea rsi, [rsp + 1024]
    lea rdx, [rsp + 512]
    mov rcx, r14
    lea r8,  [rsp + 0]
    mov r9,  r13
    call bn_mont_exp

    ; Convert out_bn to k-byte big-endian in em_out
    mov rdi, [rbp + 16]         ; em_out
    mov rsi, r12                ; k
    lea rdx, [rsp + 1536]
    mov rcx, r13
    call bn_to_be

    mov rax, [rbp + 24]         ; out_k_ptr
    test rax, rax
    jz .ok
    mov [rax], r12
.ok:
    xor eax, eax
    jmp .ret
.fail_pop2:
    add rsp, 16
.fail:
    mov rax, -1
.ret:
    add rsp, 2056
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: rsa_pkcs1_verify(rdi=n, rsi=n_len, rdx=e, rcx=e_len, r8=hash, r9=hash_len, [rbp+16]=sig, [rbp+24]=sig_len) -> rax (0 ok, -1 err)
rsa_pkcs1_verify:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: em[512] + k[8] + saved(16) = 536B (8+48+536=592=16*37)
    sub rsp, 536
    mov r12, r8                 ; hash
    mov r13, r9                 ; hash_len (32 or 48)

    ; rsa_raw_pub_op(n, n_len, e, e_len, sig, sig_len, em, &k)
    sub rsp, 16
    lea rax, [rsp + 16 + 0]
    mov [rsp + 0], rax          ; em_out
    lea rax, [rsp + 16 + 512]
    mov [rsp + 8], rax          ; &k
    mov r8, [rbp + 16]          ; sig
    mov r9, [rbp + 24]          ; sig_len
    call rsa_raw_pub_op
    add rsp, 16
    test rax, rax
    jnz .fail

    mov rbx, [rsp + 512]        ; k
    ; Select DigestInfo prefix (19 bytes)
    lea r14, [rel pkcs1_prefix_sha256]
    cmp r13, 32
    je .pref_ok
    lea r14, [rel pkcs1_prefix_sha384]
    cmp r13, 48
    jne .fail
.pref_ok:
    ; tLen = 19 + hash_len; need k >= tLen + 11 (00 01 FF*8 00)
    lea r15, [r13 + 19]         ; tLen
    lea rax, [r15 + 11]
    cmp rbx, rax
    jb .fail

    ; Check em[0] == 0x00, em[1] == 0x01
    cmp byte [rsp + 0], 0x00
    jne .fail
    cmp byte [rsp + 1], 0x01
    jne .fail

    ; psEnd = k - tLen - 1; em[2 .. psEnd-1] == 0xFF, em[psEnd] == 0x00
    mov rcx, rbx
    sub rcx, r15
    dec rcx                     ; psEnd
    mov r8, 2
.ff_loop:
    cmp r8, rcx
    jae .chk_sep
    cmp byte [rsp + r8], 0xFF
    jne .fail
    inc r8
    jmp .ff_loop
.chk_sep:
    cmp byte [rsp + rcx], 0x00
    jne .fail

    ; Check 19-byte DigestInfo prefix
    lea rdi, [rsp + rcx + 1]
    mov rsi, r14
    mov edx, 19
    push rcx
    call mem_cmp
    pop rcx
    test rax, rax
    jnz .fail

    ; Check hash bytes
    lea rdi, [rsp + rcx + 20]
    mov rsi, r12
    mov rdx, r13
    call mem_cmp
    test rax, rax
    jnz .fail

    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    add rsp, 536
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: rsa_pss_verify(rdi=n, rsi=n_len, rdx=e, rcx=e_len, r8=hash, r9=hash_len, [rbp+16]=sig, [rbp+24]=sig_len) -> rax (0 ok, -1 err)
; RFC 8017 Section 9.1.2 (MGF1 with same hash, sLen = hLen: 32 or 48).
rsa_pss_verify:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: em[512] + db[512] + mgf_in[64] + mgf_out[64] + mprime[128] + hprime[64] + locals(32) = 1376B -> 1384B (8+48+1384=1440=16*90)
    sub rsp, 1384
    ; [0..511]     : em
    ; [512..1023]  : db
    ; [1024..1087] : mgf_in
    ; [1088..1151] : mgf_out
    ; [1152..1279] : mprime
    ; [1280..1343] : hprime
    ; [1344]       : k (qword)
    ; [1352]       : top_n_byte (qword)
    ; [1360]       : db_len
    ; [1368]       : em_ptr
    mov r12, r8                 ; mHash
    mov r13, r9                 ; hLen (32 or 48; sLen = hLen)

    ; Find first non-zero byte of modulus n to compute exact modBits
    mov r10, rdi
    mov r11, rsi
.find_top:
    test r11, r11
    jz .fail
    movzx eax, byte [r10]
    test al, al
    jnz .got_top
    inc r10
    dec r11
    jmp .find_top
.got_top:
    mov [rsp + 1352], rax       ; top non-zero byte of n

    ; rsa_raw_pub_op(n, n_len, e, e_len, sig, sig_len, em, &k)
    sub rsp, 16
    lea rax, [rsp + 16 + 0]
    mov [rsp + 0], rax
    lea rax, [rsp + 16 + 1344]
    mov [rsp + 8], rax
    mov r8, [rbp + 16]
    mov r9, [rbp + 24]
    call rsa_raw_pub_op
    add rsp, 16
    test rax, rax
    jnz .fail

    ; Compute emBits = modBits - 1, emLen, em_ptr, zbits
    mov rbx, [rsp + 1344]       ; k
    mov rax, [rsp + 1352]       ; top_n_byte (1..255)
    bsr rcx, rax                ; 0..7
    inc rcx                     ; top_bits = 1..8
    lea rax, [rbx - 1]
    shl rax, 3
    add rax, rcx                ; modBits
    dec rax                     ; emBits = modBits - 1
    lea r14, [rax + 7]
    shr r14, 3                  ; emLen = (emBits + 7) / 8

    lea r15, [rsp + 0]          ; em_ptr
    cmp r14, rbx
    je .em_ptr_ok
    ; modBits % 8 == 1 -> top byte of em[0] must be 0x00, EM starts at em + 1
    cmp byte [rsp + 0], 0
    jne .fail
    inc r15
.em_ptr_ok:
    mov [rsp + 1368], r15       ; em_ptr

    ; zbits = 8 * emLen - emBits (0..7)
    mov rcx, r14
    shl rcx, 3
    sub rcx, rax                ; rcx = zbits (0..7)
    ; Check top zbits of EM[0] are zero
    test rcx, rcx
    jz .zbits_ok
    mov edx, 0xFF
    mov eax, 8
    sub eax, ecx
    mov ecx, eax                ; 8 - zbits
    shl edx, cl
    and edx, 0xFF
    movzx eax, byte [r15]
    test eax, edx
    jnz .fail
    ; Recompute zbits = 8 - cl
    mov eax, 8
    sub eax, ecx
    mov ecx, eax
.zbits_ok:
    mov [rsp + 1376], rcx       ; zbits

    ; Check emLen >= hLen + sLen + 2 (sLen == hLen)
    lea rax, [r13 + r13 + 2]
    cmp r14, rax
    jb .fail

    ; Check EM[emLen - 1] == 0xbc
    cmp byte [r15 + r14 - 1], 0xbc
    jne .fail

    ; dbLen = emLen - hLen - 1
    mov rbx, r14
    sub rbx, r13
    dec rbx
    mov [rsp + 1360], rbx       ; dbLen

    ; Copy maskedDB (EM[0..dbLen-1]) to db ([rsp+512])
    lea rdi, [rsp + 512]
    mov rsi, r15
    mov rdx, rbx
    call mem_copy

    ; Copy H (EM[dbLen..dbLen+hLen-1]) to mgf_in ([rsp+1024])
    lea rdi, [rsp + 1024]
    lea rsi, [r15 + rbx]
    mov rdx, r13
    call mem_copy

    ; MGF1(H, hLen, dbLen) XORed directly into db
    xor r14d, r14d              ; counter = 0
    xor r15, r15                ; db offset = 0
.mgf_loop:
    cmp r15, rbx
    jae .mgf_done
    mov eax, r14d
    bswap eax
    mov [rsp + 1024 + r13], eax ; append BE32(counter)

    lea rdi, [rsp + 1024]
    lea rsi, [r13 + 4]
    lea rdx, [rsp + 1088]
    cmp r13, 32
    je .mgf_256
    call sha384_oneshot
    jmp .mgf_xor
.mgf_256:
    call sha256_oneshot
.mgf_xor:
    xor ecx, ecx
.xor_bytes:
    cmp rcx, r13
    jae .mgf_next
    lea rax, [r15 + rcx]
    cmp rax, rbx
    jae .mgf_done
    mov dl, [rsp + 1088 + rcx]
    xor [rsp + 512 + rax], dl
    inc rcx
    jmp .xor_bytes
.mgf_next:
    add r15, r13
    inc r14d
    jmp .mgf_loop

.mgf_done:
    ; Clear leftmost zbits of DB[0]
    mov rcx, [rsp + 1376]       ; zbits
    mov eax, 0xFF
    shr eax, cl
    and [rsp + 512], al

    ; Check DB[0 .. dbLen - sLen - 2] == 0x00 and DB[dbLen - sLen - 1] == 0x01
    mov rcx, rbx
    sub rcx, r13
    dec rcx                     ; ps_end = dbLen - sLen - 1
    xor r8, r8
.chk_ps:
    cmp r8, rcx
    jae .chk_one
    cmp byte [rsp + 512 + r8], 0x00
    jne .fail
    inc r8
    jmp .chk_ps
.chk_one:
    cmp byte [rsp + 512 + rcx], 0x01
    jne .fail

    ; Build M' = 0x00*8 || mHash[hLen] || salt[sLen] at [rsp + 1152]
    mov qword [rsp + 1152], 0
    lea rdi, [rsp + 1152 + 8]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    lea rdi, [rsp + 1152 + 8 + r13]
    lea rsi, [rsp + 512 + rbx]
    sub rsi, r13                ; salt = DB + dbLen - sLen
    mov rdx, r13
    call mem_copy

    ; H' = Hash(M', 8 + 2*hLen) -> hprime ([rsp + 1280])
    lea rdi, [rsp + 1152]
    lea rsi, [r13 + r13 + 8]
    lea rdx, [rsp + 1280]
    cmp r13, 32
    je .h_256
    call sha384_oneshot
    jmp .cmp_h
.h_256:
    call sha256_oneshot
.cmp_h:
    ; Compare H' vs H (in mgf_in[0..hLen-1])
    lea rdi, [rsp + 1280]
    lea rsi, [rsp + 1024]
    mov rdx, r13
    call mem_cmp
    test rax, rax
    jnz .fail

    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    add rsp, 1384
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; SECTION 5: ASN.1 DER TLV Parser & X.509v3 Certificate Parser
; ============================================================================

; Internal: asn1_read_tlv(rdi=cur, rsi=end, rdx=out_tlv) -> rax = next_ptr or 0 on err
asn1_read_tlv:
    cmp rdi, rsi
    jae .err
    mov [rdx + TLV_RAW_PTR], rdi
    movzx eax, byte [rdi]
    mov [rdx + TLV_TAG], rax
    inc rdi
    cmp rdi, rsi
    jae .err

    movzx ecx, byte [rdi]
    inc rdi
    test ecx, 0x80
    jnz .long_len
    mov rax, rcx
    jmp .have_len

.long_len:
    and ecx, 0x7F
    test ecx, ecx
    jz .err                     ; indefinite length forbidden in DER
    cmp ecx, 4
    ja .err
    lea r8, [rdi + rcx]
    cmp r8, rsi
    ja .err
    xor eax, eax
.lloop:
    shl rax, 8
    movzx r9d, byte [rdi]
    or  rax, r9
    inc rdi
    dec ecx
    jnz .lloop

.have_len:
    mov r8, rsi
    sub r8, rdi                 ; remaining bytes
    cmp rax, r8
    ja .err
    mov [rdx + TLV_VAL_PTR], rdi
    mov [rdx + TLV_VAL_LEN], rax
    lea rax, [rdi + rax]
    ret
.err:
    xor eax, eax
    ret

; Internal: oid_eq(rdi=tlv_ptr, rsi=oid_bytes, rdx=oid_len) -> rax (1 match, 0 no)
oid_eq:
    cmp qword [rdi + TLV_TAG], 0x06
    jne .no
    cmp [rdi + TLV_VAL_LEN], rdx
    jne .no
    mov rdi, [rdi + TLV_VAL_PTR]
    call mem_cmp
    test rax, rax
    setz al
    movzx eax, al
    ret
.no:
    xor eax, eax
    ret

; Internal: parse_2dig(rdi=ptr) -> rax (0..99 or -1)
parse_2dig:
    movzx eax, byte [rdi]
    sub eax, '0'
    cmp eax, 9
    ja .err
    movzx ecx, byte [rdi + 1]
    sub ecx, '0'
    cmp ecx, 9
    ja .err
    imul eax, 10
    add eax, ecx
    ret
.err:
    mov rax, -1
    ret

; Internal: asn1_parse_time(rdi=tlv_ptr) -> rax = unix_sec (or -1 on err)
; Supports UTCTime (0x17: YYMMDDHHMMSSZ) and GeneralizedTime (0x18: YYYYMMDDHHMMSSZ).
asn1_parse_time:
    push rbx
    push r12
    push r13
    push r14
    push r15                    ; 5 pushes + 8 ret = 48 (16B aligned)
    mov rbx, [rdi + TLV_VAL_PTR]
    mov rcx, [rdi + TLV_VAL_LEN]
    mov rax, [rdi + TLV_TAG]
    cmp rax, 0x17
    je .utc_time
    cmp rax, 0x18
    je .gen_time
    jmp .err

.utc_time:
    cmp rcx, 13
    jne .err
    cmp byte [rbx + 12], 'Z'
    jne .err
    mov rdi, rbx
    call parse_2dig
    test rax, rax
    js .err
    cmp rax, 50
    jae .y1900
    add rax, 2000
    jmp .got_year_2
.y1900:
    add rax, 1900
.got_year_2:
    mov r12, rax                ; year
    add rbx, 2
    jmp .parse_rest

.gen_time:
    cmp rcx, 15
    jne .err
    cmp byte [rbx + 14], 'Z'
    jne .err
    mov rdi, rbx
    call parse_2dig
    test rax, rax
    js .err
    imul r12, rax, 100
    lea rdi, [rbx + 2]
    call parse_2dig
    test rax, rax
    js .err
    add r12, rax                ; year
    add rbx, 4

.parse_rest:
    ; MM, DD, hh, mm, ss at rbx[0..9]
    mov rdi, rbx
    call parse_2dig
    cmp rax, 1
    jl .err
    cmp rax, 12
    jg .err
    mov r13, rax                ; month

    lea rdi, [rbx + 2]
    call parse_2dig
    cmp rax, 1
    jl .err
    cmp rax, 31
    jg .err
    mov r14, rax                ; day

    lea rdi, [rbx + 4]
    call parse_2dig
    cmp rax, 0
    jl .err
    cmp rax, 23
    jg .err
    imul r15, rax, 3600         ; sec_of_day = hh * 3600

    lea rdi, [rbx + 6]
    call parse_2dig
    cmp rax, 0
    jl .err
    cmp rax, 59
    jg .err
    imul rax, 60
    add r15, rax

    lea rdi, [rbx + 8]
    call parse_2dig
    cmp rax, 0
    jl .err
    cmp rax, 59
    jg .err
    add r15, rax                ; sec_of_day

    ; Howard Hinnant Gregorian days-since-1970-01-01
    ; if month <= 2: year -= 1, m' = month + 9; else m' = month - 3
    cmp r13, 2
    jg .m_gt2
    dec r12
    add r13, 9
    jmp .calc_days
.m_gt2:
    sub r13, 3
.calc_days:
    ; era = year / 400 (year >= 1900 so unsigned div works)
    mov rax, r12
    xor edx, edx
    mov rcx, 400
    div rcx                     ; rax = era, rdx = yoe (0..399)
    mov rbx, rax                ; era
    mov r8, rdx                 ; yoe

    ; doy = (153 * m' + 2) / 5 + day - 1
    imul rax, r13, 153
    add rax, 2
    xor edx, edx
    mov rcx, 5
    div rcx
    add rax, r14
    dec rax                     ; doy

    ; doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    imul r9, r8, 365
    mov r10, r8
    shr r10, 2
    add r9, r10
    push rax                    ; save doy
    mov rax, r8
    xor edx, edx
    mov rcx, 100
    div rcx
    sub r9, rax
    pop rax                     ; doy
    add r9, rax                 ; doe

    ; days = era * 146097 + doe - 719468
    imul rax, rbx, 146097
    add rax, r9
    sub rax, 719468
    imul rax, 86400
    add rax, r15
    jmp .ret
.err:
    mov rax, -1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: x509_parse_spki(rdi=spki_raw, rsi=spki_len, rdx=out_cert) -> rax (0 ok, -1 err)
; Populates XC_PUB_TYPE, XC_KEY_A_PTR/LEN, XC_KEY_B_PTR/LEN from SubjectPublicKeyInfo DER.
x509_parse_spki:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: tlv[32] + tlv2[32] + tlv3[32] = 96B -> 104B? 5 pushes + 8 ret = 48 -> 96B (144=16*9)!
    sub rsp, 96
    mov rbx, rdx                ; out_cert
    mov dword [rbx + XC_PUB_TYPE], PUB_UNKNOWN

    lea rsi, [rdi + rsi]        ; end
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err

    mov r13, [rsp + TLV_VAL_PTR]
    mov r14, r13
    add r14, [rsp + TLV_VAL_LEN] ; spki_end

    ; 1. algorithm AlgorithmIdentifier (SEQUENCE)
    mov rdi, r13
    mov rsi, r14
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err
    mov r13, rax                ; save pos for subjectPublicKey BIT STRING

    mov rdi, [rsp + TLV_VAL_PTR]
    mov r15, rdi
    add r15, [rsp + TLV_VAL_LEN] ; alg_end

    ; Read algorithm OID -> tlv2 ([rsp+32])
    mov rsi, r15
    lea rdx, [rsp + 32]
    call asn1_read_tlv
    test rax, rax
    jz .err
    mov r12, rax                ; params ptr

    ; Check rsaEncryption?
    lea rdi, [rsp + 32]
    lea rsi, [rel oid_rsa_enc]
    mov edx, 9
    call oid_eq
    test eax, eax
    jnz .parse_rsa

    ; Check id-ecPublicKey?
    lea rdi, [rsp + 32]
    lea rsi, [rel oid_ec_pubkey]
    mov edx, 7
    call oid_eq
    test eax, eax
    jz .done_unknown            ; unsupported key type (e.g. Ed25519/DSA root), still valid parse!

    ; EC key: read curve OID from params -> tlv3 ([rsp+64])
    mov rdi, r12
    mov rsi, r15
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .done_unknown

    lea rdi, [rsp + 64]
    lea rsi, [rel oid_prime256v1]
    mov edx, 8
    call oid_eq
    test eax, eax
    jnz .ec_p256

    lea rdi, [rsp + 64]
    lea rsi, [rel oid_secp384r1]
    mov edx, 5
    call oid_eq
    test eax, eax
    jz .done_unknown

    mov r15d, PUB_EC_P384
    mov r12d, 97                ; expected uncompressed point len
    jmp .read_ec_bits

.ec_p256:
    mov r15d, PUB_EC_P256
    mov r12d, 65

.read_ec_bits:
    ; Read subjectPublicKey BIT STRING at r13..r14
    mov rdi, r13
    mov rsi, r14
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x03
    jne .err
    mov rax, [rsp + TLV_VAL_PTR]
    mov rcx, [rsp + TLV_VAL_LEN]
    cmp rcx, 2
    jb .err
    cmp byte [rax], 0           ; unused bits == 0
    jne .err
    inc rax
    dec rcx
    cmp rcx, r12
    jne .done_unknown           ; compressed or wrong length
    cmp byte [rax], 0x04        ; uncompressed point
    jne .done_unknown
    mov [rbx + XC_PUB_TYPE], r15d
    mov [rbx + XC_KEY_A_PTR], rax
    mov [rbx + XC_KEY_A_LEN], rcx
    jmp .done_ok

.parse_rsa:
    ; Read subjectPublicKey BIT STRING at r13..r14
    mov rdi, r13
    mov rsi, r14
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x03
    jne .err
    mov rax, [rsp + TLV_VAL_PTR]
    mov rcx, [rsp + TLV_VAL_LEN]
    cmp rcx, 2
    jb .err
    cmp byte [rax], 0
    jne .err
    inc rax
    dec rcx
    ; Inside BIT STRING: RSAPublicKey ::= SEQUENCE { modulus INTEGER, publicExponent INTEGER }
    mov rdi, rax
    lea rsi, [rax + rcx]
    lea rdx, [rsp + 32]
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + 32 + TLV_TAG], 0x30
    jne .err
    mov r13, [rsp + 32 + TLV_VAL_PTR]
    mov r14, r13
    add r14, [rsp + 32 + TLV_VAL_LEN]

    ; modulus INTEGER -> tlv3
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + 64 + TLV_TAG], 0x02
    jne .err
    mov rcx, [rsp + 64 + TLV_VAL_PTR]
    mov [rbx + XC_KEY_A_PTR], rcx
    mov rcx, [rsp + 64 + TLV_VAL_LEN]
    mov [rbx + XC_KEY_A_LEN], rcx

    ; exponent INTEGER -> tlv3
    mov rdi, rax
    mov rsi, r14
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + 64 + TLV_TAG], 0x02
    jne .err
    mov rcx, [rsp + 64 + TLV_VAL_PTR]
    mov [rbx + XC_KEY_B_PTR], rcx
    mov rcx, [rsp + 64 + TLV_VAL_LEN]
    mov [rbx + XC_KEY_B_LEN], rcx
    mov dword [rbx + XC_PUB_TYPE], PUB_RSA

.done_unknown:
.done_ok:
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: x509_parse_sig_alg(rdi=alg_seq_val, rsi=alg_seq_len) -> rax = SIG_*
x509_parse_sig_alg:
    push rbx
    push r12
    push r13
    sub rsp, 96                 ; 3 TLVs (8+24+96=128=16*8)
    lea r12, [rdi + rsi]        ; end
    mov rsi, r12
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .unknown
    mov r13, rax                ; params ptr

    mov rdi, rsp
    lea rsi, [rel oid_rsa_sha256]
    mov edx, 9
    call oid_eq
    test eax, eax
    jnz .ret_rsa256

    mov rdi, rsp
    lea rsi, [rel oid_rsa_sha384]
    mov edx, 9
    call oid_eq
    test eax, eax
    jnz .ret_rsa384

    mov rdi, rsp
    lea rsi, [rel oid_ecdsa_sha256]
    mov edx, 8
    call oid_eq
    test eax, eax
    jnz .ret_ec256

    mov rdi, rsp
    lea rsi, [rel oid_ecdsa_sha384]
    mov edx, 8
    call oid_eq
    test eax, eax
    jnz .ret_ec384

    mov rdi, rsp
    lea rsi, [rel oid_rsa_pss]
    mov edx, 9
    call oid_eq
    test eax, eax
    jz .unknown

    ; Parse RSASSA-PSS-params SEQUENCE -> [0] HashAlgorithm -> SEQUENCE -> OID
    mov rdi, r13
    mov rsi, r12
    lea rdx, [rsp + 32]
    call asn1_read_tlv
    test rax, rax
    jz .unknown
    cmp qword [rsp + 32 + TLV_TAG], 0x30
    jne .unknown
    mov rdi, [rsp + 32 + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + 32 + TLV_VAL_LEN]
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .unknown
    cmp qword [rsp + 64 + TLV_TAG], 0xA0
    jne .unknown
    mov rdi, [rsp + 64 + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + 64 + TLV_VAL_LEN]
    lea rdx, [rsp + 32]
    call asn1_read_tlv
    test rax, rax
    jz .unknown
    cmp qword [rsp + 32 + TLV_TAG], 0x30
    jne .unknown
    mov rdi, [rsp + 32 + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + 32 + TLV_VAL_LEN]
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .unknown

    lea rdi, [rsp + 64]
    lea rsi, [rel oid_sha256]
    mov edx, 9
    call oid_eq
    test eax, eax
    jnz .ret_pss256

    lea rdi, [rsp + 64]
    lea rsi, [rel oid_sha384]
    mov edx, 9
    call oid_eq
    test eax, eax
    jnz .ret_pss384
    jmp .unknown

.ret_rsa256:
    mov eax, SIG_RSA_SHA256
    jmp .ret
.ret_rsa384:
    mov eax, SIG_RSA_SHA384
    jmp .ret
.ret_ec256:
    mov eax, SIG_ECDSA_SHA256
    jmp .ret
.ret_ec384:
    mov eax, SIG_ECDSA_SHA384
    jmp .ret
.ret_pss256:
    mov eax, SIG_RSA_PSS_256
    jmp .ret
.ret_pss384:
    mov eax, SIG_RSA_PSS_384
    jmp .ret
.unknown:
    xor eax, eax
.ret:
    add rsp, 96
    pop r13
    pop r12
    pop rbx
    ret

; Internal: x509_parse_cert(rdi=der, rsi=der_len, rdx=out_xc) -> rax (0 ok, -1 err)
x509_parse_cert:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: 4 TLVs (128B) + locals (24B) = 152B (8+48+152=208=16*13)
    sub rsp, 152
    ; [0..31]   tlv1
    ; [32..63]  tlv2
    ; [64..95]  tlv3
    ; [96..127] tlv4
    ; [128]     cert_end
    ; [136]     tbs_end
    ; [144]     ext_cur
    mov rbx, rdx                ; out_xc
    mov r12, rdi                ; der
    mov r13, rsi                ; der_len

    mov rdi, rbx
    mov esi, XC_SIZE
    call mem_zero
    mov dword [rbx + XC_IS_CA], -1

    ; Outer Certificate SEQUENCE
    mov rdi, r12
    lea rsi, [r12 + r13]
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err

    mov r14, [rsp + TLV_VAL_PTR]
    mov r15, r14
    add r15, [rsp + TLV_VAL_LEN]
    mov [rsp + 128], r15        ; cert_end

    ; 1. tbsCertificate SEQUENCE
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err
    mov r14, rax                ; next field in Certificate (signatureAlgorithm)
    mov rcx, [rsp + TLV_RAW_PTR]
    mov [rbx + XC_TBS_PTR], rcx
    sub rax, rcx
    mov [rbx + XC_TBS_LEN], rax

    ; Save tbs inner bounds in r12 (cur), [rsp+136] (tbs_end)
    mov r12, [rsp + TLV_VAL_PTR]
    mov rax, r12
    add rax, [rsp + TLV_VAL_LEN]
    mov [rsp + 136], rax

    ; 2. signatureAlgorithm AlgorithmIdentifier
    mov rdi, r14
    mov rsi, [rsp + 128]
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err
    mov r14, rax
    mov rdi, [rsp + TLV_VAL_PTR]
    mov rsi, [rsp + TLV_VAL_LEN]
    call x509_parse_sig_alg
    mov [rbx + XC_SIG_ALG], eax

    ; 3. signatureValue BIT STRING
    mov rdi, r14
    mov rsi, [rsp + 128]
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x03
    jne .err
    mov rax, [rsp + TLV_VAL_PTR]
    mov rcx, [rsp + TLV_VAL_LEN]
    cmp rcx, 2
    jb .err
    cmp byte [rax], 0           ; unused bits == 0
    jne .err
    inc rax
    dec rcx
    mov [rbx + XC_SIG_PTR], rax
    mov [rbx + XC_SIG_LEN], rcx

    ; --- Now walk TBSCertificate fields (r12 .. [rsp+136]) ---
    mov r15, [rsp + 136]        ; tbs_end

    ; Optional version [0] EXPLICIT (0xA0)
    mov rdi, r12
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0xA0
    jne .have_serial
    ; Advance to serialNumber
    mov rdi, rax
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
.have_serial:
    cmp qword [rsp + TLV_TAG], 0x02 ; serialNumber INTEGER
    jne .err

    ; signature AlgorithmIdentifier (skip)
    mov rdi, rax
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err

    ; issuer Name SEQUENCE (save raw DER)
    mov rdi, rax
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err
    mov rcx, [rsp + TLV_RAW_PTR]
    mov [rbx + XC_ISSUER_PTR], rcx
    mov rdx, rax
    sub rdx, rcx
    mov [rbx + XC_ISSUER_LEN], rdx

    ; validity SEQUENCE { notBefore, notAfter }
    mov rdi, rax
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err
    mov r12, rax                ; next TBS field (subject)

    mov rdi, [rsp + TLV_VAL_PTR]
    mov r14, rdi
    add r14, [rsp + TLV_VAL_LEN]
    mov rsi, r14
    lea rdx, [rsp + 32]
    call asn1_read_tlv
    test rax, rax
    jz .err
    push rax
    lea rdi, [rsp + 8 + 32]
    call asn1_parse_time
    pop rdi
    cmp rax, -1
    je .err
    mov [rbx + XC_NOT_BEFORE], rax

    mov rsi, r14
    lea rdx, [rsp + 32]
    call asn1_read_tlv
    test rax, rax
    jz .err
    lea rdi, [rsp + 32]
    call asn1_parse_time
    cmp rax, -1
    je .err
    mov [rbx + XC_NOT_AFTER], rax

    ; subject Name SEQUENCE (save raw DER + scan for CN 2.5.4.3)
    mov rdi, r12
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err
    mov r12, rax                ; next TBS field (SPKI)
    mov rcx, [rsp + TLV_RAW_PTR]
    mov [rbx + XC_SUBJ_PTR], rcx
    mov rdx, rax
    sub rdx, rcx
    mov [rbx + XC_SUBJ_LEN], rdx

    ; Scan Subject RDNs for CN (2.5.4.3)
    mov r13, [rsp + TLV_VAL_PTR]
    mov r14, r13
    add r14, [rsp + TLV_VAL_LEN]
.rdn_loop:
    cmp r13, r14
    jae .rdn_done
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rsp + 32]         ; SET (0x31)
    call asn1_read_tlv
    test rax, rax
    jz .rdn_done
    mov r13, rax
    cmp qword [rsp + 32 + TLV_TAG], 0x31
    jne .rdn_loop
    ; Walk AttributeTypeAndValue SEQUENCEs inside SET
    mov rbp, [rsp + 32 + TLV_VAL_PTR]
    mov rax, rbp
    add rax, [rsp + 32 + TLV_VAL_LEN]
    mov [rsp + 144], rax        ; set_end
.atv_loop:
    cmp rbp, [rsp + 144]
    jae .rdn_loop
    mov rdi, rbp
    mov rsi, [rsp + 144]
    lea rdx, [rsp + 64]         ; SEQUENCE (0x30)
    call asn1_read_tlv
    test rax, rax
    jz .rdn_loop
    mov rbp, rax
    cmp qword [rsp + 64 + TLV_TAG], 0x30
    jne .atv_loop
    mov rdi, [rsp + 64 + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + 64 + TLV_VAL_LEN]
    lea rdx, [rsp + 96]         ; OID
    push rsi
    call asn1_read_tlv
    pop rsi
    test rax, rax
    jz .atv_loop
    push rax
    push rsi
    lea rdi, [rsp + 16 + 96]
    lea rsi, [rel oid_cn]
    mov edx, 3
    call oid_eq
    pop rsi
    pop rdi
    test eax, eax
    jz .atv_loop
    ; Read CN value
    lea rdx, [rsp + 96]
    call asn1_read_tlv
    test rax, rax
    jz .atv_loop
    mov rax, [rsp + 96 + TLV_VAL_PTR]
    mov [rbx + XC_CN_PTR], rax
    mov rax, [rsp + 96 + TLV_VAL_LEN]
    mov [rbx + XC_CN_LEN], rax
    jmp .atv_loop
.rdn_done:

    ; subjectPublicKeyInfo SEQUENCE
    mov rdi, r12
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .err
    cmp qword [rsp + TLV_TAG], 0x30
    jne .err
    mov r12, rax                ; remaining optional TBS fields
    mov rcx, [rsp + TLV_RAW_PTR]
    mov [rbx + XC_SPKI_PTR], rcx
    mov rdx, rax
    sub rdx, rcx
    mov [rbx + XC_SPKI_LEN], rdx

    mov rdi, rcx
    mov rsi, rdx
    mov rdx, rbx
    call x509_parse_spki
    test rax, rax
    jnz .err

    ; Optional TBS fields: [1] issuerUniqueID, [2] subjectUniqueID, [3] extensions (0xA3)
.opt_loop:
    cmp r12, r15
    jae .ok
    mov rdi, r12
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .ok
    mov r12, rax
    cmp qword [rsp + TLV_TAG], 0xA3
    jne .opt_loop

    ; Inside [3]: SEQUENCE of Extension
    mov rdi, [rsp + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + TLV_VAL_LEN]
    lea rdx, [rsp + 32]
    call asn1_read_tlv
    test rax, rax
    jz .ok
    cmp qword [rsp + 32 + TLV_TAG], 0x30
    jne .ok

    mov r13, [rsp + 32 + TLV_VAL_PTR]
    mov r14, r13
    add r14, [rsp + 32 + TLV_VAL_LEN] ; exts_end
.ext_loop:
    cmp r13, r14
    jae .ok
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rsp + 32]         ; Extension SEQUENCE
    call asn1_read_tlv
    test rax, rax
    jz .ok
    mov r13, rax
    cmp qword [rsp + 32 + TLV_TAG], 0x30
    jne .ext_loop

    mov rdi, [rsp + 32 + TLV_VAL_PTR]
    mov rbp, rdi
    add rbp, [rsp + 32 + TLV_VAL_LEN] ; ext_end
    ; extnID OID -> tlv3 ([rsp+64])
    mov rsi, rbp
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .ext_loop
    ; Optional critical BOOLEAN (0x01) -> tlv4 ([rsp+96])
    mov rdi, rax
    mov rsi, rbp
    lea rdx, [rsp + 96]
    call asn1_read_tlv
    test rax, rax
    jz .ext_loop
    cmp qword [rsp + 96 + TLV_TAG], 0x01
    jne .have_ext_val
    mov rdi, rax
    mov rsi, rbp
    lea rdx, [rsp + 96]
    call asn1_read_tlv
    test rax, rax
    jz .ext_loop
.have_ext_val:
    cmp qword [rsp + 96 + TLV_TAG], 0x04 ; OCTET STRING
    jne .ext_loop

    ; Check SAN OID (2.5.29.17)
    lea rdi, [rsp + 64]
    lea rsi, [rel oid_san]
    mov edx, 3
    call oid_eq
    test eax, eax
    jnz .parse_san

    ; Check BasicConstraints OID (2.5.29.19)
    lea rdi, [rsp + 64]
    lea rsi, [rel oid_bc]
    mov edx, 3
    call oid_eq
    test eax, eax
    jz .ext_loop

    ; BasicConstraints: SEQUENCE { cA BOOLEAN DEFAULT FALSE, ... }
    mov dword [rbx + XC_IS_CA], 0
    mov rdi, [rsp + 96 + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + 96 + TLV_VAL_LEN]
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .ext_loop
    cmp qword [rsp + 64 + TLV_TAG], 0x30
    jne .ext_loop
    cmp qword [rsp + 64 + TLV_VAL_LEN], 0
    je .ext_loop
    mov rdi, [rsp + 64 + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + 64 + TLV_VAL_LEN]
    lea rdx, [rsp + 96]
    call asn1_read_tlv
    test rax, rax
    jz .ext_loop
    cmp qword [rsp + 96 + TLV_TAG], 0x01 ; BOOLEAN
    jne .ext_loop
    cmp qword [rsp + 96 + TLV_VAL_LEN], 1
    jne .ext_loop
    mov rax, [rsp + 96 + TLV_VAL_PTR]
    cmp byte [rax], 0
    je .ext_loop
    mov dword [rbx + XC_IS_CA], 1
    jmp .ext_loop

.parse_san:
    ; SubjectAltName: SEQUENCE of GeneralName
    mov rdi, [rsp + 96 + TLV_VAL_PTR]
    mov rsi, rdi
    add rsi, [rsp + 96 + TLV_VAL_LEN]
    lea rdx, [rsp + 64]
    call asn1_read_tlv
    test rax, rax
    jz .ext_loop
    cmp qword [rsp + 64 + TLV_TAG], 0x30
    jne .ext_loop
    mov rax, [rsp + 64 + TLV_VAL_PTR]
    mov [rbx + XC_SAN_PTR], rax
    mov rax, [rsp + 64 + TLV_VAL_LEN]
    mov [rbx + XC_SAN_LEN], rax
    jmp .ext_loop

.ok:
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 152
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; SECTION 6: X.509 Signature Verification & Hostname Matching
; ============================================================================

; Internal: x509_verify_ecdsa_der(rdi=curve, rsi=pub_pt, rdx=hash, rcx=hash_len, r8=der_sig, r9=der_sig_len) -> rax (0 ok, -1 err)
x509_verify_ecdsa_der:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104                ; 3 TLVs (96B) + 8B align (8+48+104=160=16*10)
    mov r12, rdi                ; curve
    mov r13, rsi                ; pub_pt
    mov r14, rdx                ; hash
    mov r15, rcx                ; hash_len

    ; Parse SEQUENCE { INTEGER r, INTEGER s }
    mov rdi, r8
    lea rsi, [r8 + r9]
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .fail
    cmp qword [rsp + TLV_TAG], 0x30
    jne .fail

    mov rdi, [rsp + TLV_VAL_PTR]
    mov rbx, rdi
    add rbx, [rsp + TLV_VAL_LEN] ; seq_end

    mov rsi, rbx
    lea rdx, [rsp + 32]         ; r TLV
    call asn1_read_tlv
    test rax, rax
    jz .fail
    cmp qword [rsp + 32 + TLV_TAG], 0x02
    jne .fail

    mov rdi, rax
    mov rsi, rbx
    lea rdx, [rsp + 64]         ; s TLV
    call asn1_read_tlv
    test rax, rax
    jz .fail
    cmp qword [rsp + 64 + TLV_TAG], 0x02
    jne .fail
    cmp rax, rbx                ; no trailing garbage inside SEQUENCE
    jne .fail

    ; Reject negative DER integers (MSB set on first byte)
    mov rax, [rsp + 32 + TLV_VAL_PTR]
    cmp qword [rsp + 32 + TLV_VAL_LEN], 0
    je .fail
    test byte [rax], 0x80
    jnz .fail
    mov rcx, [rsp + 64 + TLV_VAL_PTR]
    cmp qword [rsp + 64 + TLV_VAL_LEN], 0
    je .fail
    test byte [rcx], 0x80
    jnz .fail

    ; Call ecdsa_verify(curve, pub_pt, hash, hash_len, r, r_len, s, s_len)
    sub rsp, 16
    mov [rsp + 0], rcx          ; s_be
    mov rdx, [rsp + 16 + 64 + TLV_VAL_LEN]
    mov [rsp + 8], rdx          ; s_len
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    mov rcx, r15
    mov r8,  rax                ; r_be
    mov r9,  [rsp + 16 + 32 + TLV_VAL_LEN]
    call ecdsa_verify
    add rsp, 16
    jmp .ret
.fail:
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

; Internal: x509_verify_cert_sig(rdi=subject_xc, rsi=issuer_spki_ptr, rdx=issuer_spki_len) -> rax (0 ok, -1 err)
x509_verify_cert_sig:
    push rbp
    push rbx
    push r12
    push r13
    ; Stack: issuer_xc[176] + hash[48] + pad[8] = 232B (8+32+232=272=16*17)
    sub rsp, 232
    mov rbx, rdi                ; subject_xc

    ; Parse issuer SPKI into [rsp + 0]
    mov rdi, rsi
    mov rsi, rdx
    mov rdx, rsp
    call x509_parse_spki
    test rax, rax
    jnz .fail

    mov eax, [rbx + XC_SIG_ALG]
    cmp eax, SIG_RSA_SHA256
    je .rsa_256
    cmp eax, SIG_RSA_SHA384
    je .rsa_384
    cmp eax, SIG_RSA_PSS_256
    je .pss_256
    cmp eax, SIG_RSA_PSS_384
    je .pss_384
    cmp eax, SIG_ECDSA_SHA256
    je .ec_256
    cmp eax, SIG_ECDSA_SHA384
    je .ec_384
    jmp .fail

.rsa_256:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    mov rdi, [rbx + XC_TBS_PTR]
    mov rsi, [rbx + XC_TBS_LEN]
    lea rdx, [rsp + 176]
    call sha256_oneshot
    mov r9d, 32
    jmp .do_rsa_pkcs1

.rsa_384:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    mov rdi, [rbx + XC_TBS_PTR]
    mov rsi, [rbx + XC_TBS_LEN]
    lea rdx, [rsp + 176]
    call sha384_oneshot
    mov r9d, 48

.do_rsa_pkcs1:
    sub rsp, 16
    mov rax, [rbx + XC_SIG_PTR]
    mov [rsp + 0], rax
    mov rax, [rbx + XC_SIG_LEN]
    mov [rsp + 8], rax
    mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    lea r8,  [rsp + 16 + 176]
    call rsa_pkcs1_verify
    add rsp, 16
    jmp .ret

.pss_256:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    mov rdi, [rbx + XC_TBS_PTR]
    mov rsi, [rbx + XC_TBS_LEN]
    lea rdx, [rsp + 176]
    call sha256_oneshot
    mov r9d, 32
    jmp .do_rsa_pss

.pss_384:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    mov rdi, [rbx + XC_TBS_PTR]
    mov rsi, [rbx + XC_TBS_LEN]
    lea rdx, [rsp + 176]
    call sha384_oneshot
    mov r9d, 48

.do_rsa_pss:
    sub rsp, 16
    mov rax, [rbx + XC_SIG_PTR]
    mov [rsp + 0], rax
    mov rax, [rbx + XC_SIG_LEN]
    mov [rsp + 8], rax
    mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    lea r8,  [rsp + 16 + 176]
    call rsa_pss_verify
    add rsp, 16
    jmp .ret

.ec_256:
    mov rdi, [rbx + XC_TBS_PTR]
    mov rsi, [rbx + XC_TBS_LEN]
    lea rdx, [rsp + 176]
    call sha256_oneshot
    mov rcx, 32
    jmp .do_ec

.ec_384:
    mov rdi, [rbx + XC_TBS_PTR]
    mov rsi, [rbx + XC_TBS_LEN]
    lea rdx, [rsp + 176]
    call sha384_oneshot
    mov rcx, 48

.do_ec:
    lea rdi, [rel curve_p256]
    cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P256
    je .ec_crv_ok
    lea rdi, [rel curve_p384]
    cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P384
    jne .fail
.ec_crv_ok:
    mov rsi, [rsp + XC_KEY_A_PTR]
    lea rdx, [rsp + 176]
    mov r8,  [rbx + XC_SIG_PTR]
    mov r9,  [rbx + XC_SIG_LEN]
    call x509_verify_ecdsa_der
    jmp .ret

.fail:
    mov rax, -1
.ret:
    add rsp, 232
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: x509_match_pattern(rdi=pat, rsi=pat_len, rdx=host, rcx=host_len) -> rax (1 match, 0 no)
; Exact ASCII CI match OR RFC 6125 single-label wildcard "*.foo.bar" matching "a.foo.bar".
x509_match_pattern:
    test rsi, rsi
    jz .no
    test rcx, rcx
    jz .no
    ; Check for "*." prefix
    cmp rsi, 3
    jb .exact
    cmp byte [rdi], '*'
    jne .exact
    cmp byte [rdi + 1], '.'
    jne .exact

    ; Wildcard: ensure pat[2..] contains at least one '.' and no '*'
    lea r8, [rdi + 2]           ; pat_rest
    lea r9, [rsi - 2]           ; pat_rest_len
    xor r10d, r10d              ; dot_count
    xor r11, r11
.chk_pat:
    cmp r11, r9
    jae .pat_checked
    mov al, [r8 + r11]
    cmp al, '*'
    je .no
    cmp al, '.'
    jne .pat_next
    inc r10d
.pat_next:
    inc r11
    jmp .chk_pat
.pat_checked:
    test r10d, r10d
    jz .no                      ; reject "*.tld"

    ; Find first '.' in host
    xor r11, r11
.find_dot:
    cmp r11, rcx
    jae .no                     ; no dot in host -> cannot match *.foo.bar
    cmp byte [rdx + r11], '.'
    je .got_dot
    inc r11
    jmp .find_dot
.got_dot:
    test r11, r11
    jz .no                      ; empty leftmost label
    ; Host remainder after first dot must match pat_rest exactly (ASCII CI)
    lea r10, [rdx + r11 + 1]    ; host_rest
    mov rax, rcx
    sub rax, r11
    dec rax                     ; host_rest_len
    cmp rax, r9
    jne .no
    mov rdi, r8
    mov rsi, r10
    mov rdx, r9
    call str_casecmp
    test rax, rax
    setz al
    movzx eax, al
    ret

.exact:
    cmp rsi, rcx
    jne .no
    mov r8, rsi
    mov rsi, rdx
    mov rdx, r8
    call str_casecmp
    test rax, rax
    setz al
    movzx eax, al
    ret
.no:
    xor eax, eax
    ret

; Internal: x509_check_hostname(rdi=leaf_xc, rsi=host, rdx=host_len) -> rax (0 ok, -2 mismatch)
x509_check_hostname:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 ; tlv[32] + found_dns[8] + align (8+40+48=96=16*6)
    mov rbx, rdi                ; leaf_xc
    mov r12, rsi                ; host
    mov r13, rdx                ; host_len
    mov qword [rsp + 32], 0     ; found_dns_san = 0

    mov r14, [rbx + XC_SAN_PTR]
    test r14, r14
    jz .try_cn
    mov r15, r14
    add r15, [rbx + XC_SAN_LEN]

.san_loop:
    cmp r14, r15
    jae .san_done
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call asn1_read_tlv
    test rax, rax
    jz .san_done
    mov r14, rax
    cmp qword [rsp + TLV_TAG], 0x82 ; dNSName
    jne .san_loop
    mov qword [rsp + 32], 1
    mov rdi, [rsp + TLV_VAL_PTR]
    mov rsi, [rsp + TLV_VAL_LEN]
    mov rdx, r12
    mov rcx, r13
    call x509_match_pattern
    test eax, eax
    jnz .match
    jmp .san_loop

.san_done:
    cmp qword [rsp + 32], 0
    jne .mismatch               ; RFC 6125: SAN dNSName present -> do NOT fall back to CN

.try_cn:
    mov rdi, [rbx + XC_CN_PTR]
    test rdi, rdi
    jz .mismatch
    mov rsi, [rbx + XC_CN_LEN]
    mov rdx, r12
    mov rcx, r13
    call x509_match_pattern
    test eax, eax
    jnz .match

.mismatch:
    mov rax, -2
    jmp .ret
.match:
    xor eax, eax
.ret:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; SECTION 7: Trust Store Loader (/etc/ssl/certs/ca-certificates.crt)
; ============================================================================

; Internal: b64_val(dil=ch) -> eax (0..63, -1 whitespace/ignore, -2 '=' or invalid)
b64_val:
    movzx eax, dil
    cmp al, 'A'
    jb .chk_dig
    cmp al, 'Z'
    jbe .upper
    cmp al, 'a'
    jb .inv
    cmp al, 'z'
    jbe .lower
    jmp .inv
.upper:
    sub eax, 'A'
    ret
.lower:
    sub eax, 'a' - 26
    ret
.chk_dig:
    cmp al, '0'
    jb .chk_sym
    cmp al, '9'
    ja .inv
    sub eax, '0' - 52
    ret
.chk_sym:
    cmp al, '+'
    je .plus
    cmp al, '/'
    je .slash
    cmp al, ' '
    je .ws
    cmp al, 10
    je .ws
    cmp al, 13
    je .ws
    cmp al, 9
    je .ws
    jmp .inv
.plus:
    mov eax, 62
    ret
.slash:
    mov eax, 63
    ret
.ws:
    mov eax, -1
    ret
.inv:
    mov eax, -2
    ret

; x509_load_trust_store() -> rax = root count (>=0) or -1 on error
x509_load_trust_store:
    cmp dword [rel g_trust_loaded], 0
    je .do_load
    mov eax, [rel g_trust_count]
    ret

.do_load:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: stat_buf[144] + tmp_xc[176] + locals[40] = 360B (8+48+360=416=16*26)
    sub rsp, 360
    ; [0..143]   : stat_buf
    ; [144..319] : tmp_xc
    ; [320]      : pem_buf
    ; [328]      : pem_size
    ; [336]      : der_arena
    ; [344]      : der_used
    ; [352]      : root_count

    ; Open /etc/ssl/certs/ca-certificates.crt
    mov edi, AT_FDCWD
    lea rsi, [rel ca_bundle_path]
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
%ifdef AARCH64
    test rax, rax
    jns .have_bundle
    lea rdi, [rsp + 328]
    call android_load_cas       ; Android keeps one file per root
    test rax, rax
    jz .fail
    mov [rsp + 320], rax
    mov r12, [rsp + 328]
    jmp .have_pem
.have_bundle:
%endif
    test rax, rax
    js .fail
    mov rbx, rax                ; fd

    mov rdi, rbx
    mov rsi, rsp
    call sys_fstat
    test rax, rax
    js .fail_close
    mov r12, [rsp + STAT_ST_SIZE]
    test r12, r12
    jle .fail_close
    cmp r12, 4 * 1024 * 1024
    ja .fail_close
    mov [rsp + 328], r12

    mov rdi, r12
    call mem_alloc_pages
    test rax, rax
    jz .fail_close
    mov [rsp + 320], rax        ; pem_buf

    mov rdi, rbx
    mov rsi, rax
    mov rdx, r12
    call sys_read_full
    push rax
    mov rdi, rbx
    call sys_close
    pop rax
    cmp rax, r12
    jne .fail_pem

%ifdef AARCH64
.have_pem:
%endif
    ; Allocate persistent DER arena (pem_size bytes is always >= decoded DER total)
    mov rdi, r12
    call mem_alloc_pages
    test rax, rax
    jz .fail_pem
    mov [rsp + 336], rax        ; der_arena
    mov qword [rsp + 344], 0    ; der_used
    mov qword [rsp + 352], 0    ; root_count

    mov r13, [rsp + 320]        ; cur = pem_buf
    lea r14, [r13 + r12]        ; end = pem_buf + pem_size

.scan_begin:
    mov rax, r14
    sub rax, r13
    cmp rax, PEM_BEGIN_LEN
    jb .scan_done

    ; Quick first-char check '-'
    cmp byte [r13], '-'
    jne .adv_scan
    mov rdi, r13
    lea rsi, [rel pem_begin_cert]
    mov edx, PEM_BEGIN_LEN
    call mem_cmp
    test rax, rax
    jnz .adv_scan

    add r13, PEM_BEGIN_LEN
    ; Skip to next line
.skip_eol:
    cmp r13, r14
    jae .scan_done
    mov al, [r13]
    inc r13
    cmp al, 10
    jne .skip_eol

    ; Decode Base64 into der_arena + der_used until "-----END CERTIFICATE-----"
    mov rbp, [rsp + 336]
    add rbp, [rsp + 344]        ; cert_der_start
    mov r15, rbp                ; write_ptr
    xor ebx, ebx                ; bit accumulator
    xor r12d, r12d              ; bits count

.b64_loop:
    cmp r13, r14
    jae .scan_done
    movzx edi, byte [r13]
    cmp dil, '-'
    je .check_end
    inc r13
    cmp dil, '='
    je .b64_loop
    call b64_val
    cmp eax, -1
    je .b64_loop
    cmp eax, -2
    je .b64_loop
    shl ebx, 6
    or  ebx, eax
    add r12d, 6
    cmp r12d, 8
    jb .b64_loop
    sub r12d, 8
    mov eax, ebx
    mov ecx, r12d
    shr eax, cl
    mov [r15], al
    inc r15
    jmp .b64_loop

.check_end:
    mov rax, r14
    sub rax, r13
    cmp rax, PEM_END_LEN
    jb .scan_done
    mov rdi, r13
    lea rsi, [rel pem_end_cert]
    mov edx, PEM_END_LEN
    call mem_cmp
    test rax, rax
    jnz .scan_done
    add r13, PEM_END_LEN

    ; Parse decoded DER cert
    mov r12, r15
    sub r12, rbp                ; der_len
    test r12, r12
    jz .scan_begin
    mov rdi, rbp
    mov rsi, r12
    lea rdx, [rsp + 144]        ; tmp_xc
    call x509_parse_cert
    test rax, rax
    jnz .scan_begin

    mov rax, [rsp + 352]        ; count
    cmp rax, MAX_TRUST_ROOTS
    jae .scan_done
    imul rcx, rax, TR_SIZE
    lea rdx, [rel g_trust_roots]
    add rdx, rcx
    mov [rdx + TR_DER_PTR], rbp
    mov [rdx + TR_DER_LEN], r12
    mov r8, [rsp + 144 + XC_SUBJ_PTR]
    mov [rdx + TR_SUBJ_PTR], r8
    mov r8, [rsp + 144 + XC_SUBJ_LEN]
    mov [rdx + TR_SUBJ_LEN], r8
    mov r8, [rsp + 144 + XC_SPKI_PTR]
    mov [rdx + TR_SPKI_PTR], r8
    mov r8, [rsp + 144 + XC_SPKI_LEN]
    mov [rdx + TR_SPKI_LEN], r8

    inc qword [rsp + 352]
    ; Advance der_used aligned to 8 bytes
    lea rax, [r12 + 7]
    and rax, ~7
    add [rsp + 344], rax
    jmp .scan_begin

.adv_scan:
    inc r13
    jmp .scan_begin

.scan_done:
    ; Free temporary PEM buffer
    mov rdi, [rsp + 320]
    mov rsi, [rsp + 328]
    call mem_free_pages

    mov rax, [rsp + 336]
    mov [rel g_trust_der_arena], rax
    mov eax, [rsp + 352]
    mov [rel g_trust_count], eax
    mov dword [rel g_trust_loaded], 1
    jmp .ret

.fail_pem:
    mov rdi, [rsp + 320]
    mov rsi, [rsp + 328]
    call mem_free_pages
    jmp .fail
.fail_close:
    mov rdi, rbx
    call sys_close
.fail:
    mov rax, -1
.ret:
    add rsp, 360
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; SECTION 8: Public Chain Verification & TLS 1.3 CertificateVerify
; ============================================================================

; x509_verify_chain(rdi=cert_ptrs, rsi=cert_lens_u32, rdx=cert_count, rcx=host, r8=host_len) -> rax
; Returns:
;   0  = full cryptographic verification success
;  -1  = malformed ASN.1 / empty chain
;  -2  = hostname mismatch
;  -3  = expired or not-yet-valid
;  -4  = cryptographic signature verification failure
;  -5  = untrusted issuer / self-signed not in trust store
x509_verify_chain:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: cur_xc[176] + next_xc[176] + locals[64] = 416B -> 424B (8+48+424=480=16*30)
    sub rsp, 424
    ; [0..175]   : cur_xc
    ; [176..351] : next_xc
    ; [352]      : cert_ptrs
    ; [360]      : cert_lens_u32
    ; [368]      : cert_count
    ; [376]      : host
    ; [384]      : host_len
    ; [392]      : now_unix
    ; [400]      : had_root_sig_fail
    mov [rsp + 352], rdi
    mov [rsp + 360], rsi
    mov [rsp + 368], rdx
    mov [rsp + 376], rcx
    mov [rsp + 384], r8
    mov qword [rsp + 400], 0

    test rdi, rdi
    jz .err_asn1
    test rsi, rsi
    jz .err_asn1
    test rdx, rdx
    jz .err_asn1
    cmp rdx, 16
    ja .err_asn1

    ; Ensure trust store is loaded
    call x509_load_trust_store
    test rax, rax
    jle .err_untrusted

    ; Get current Unix time
    call sys_now_unix_sec
    mov [rsp + 392], rax

    ; Parse leaf cert (cert[0]) into cur_xc
    mov rax, [rsp + 352]
    mov rdi, [rax]
    mov rcx, [rsp + 360]
    mov esi, [rcx]
    mov rdx, rsp
    call x509_parse_cert
    test rax, rax
    jnz .err_asn1

    ; Check leaf validity window
    mov rax, [rsp + 392]
    cmp rax, [rsp + XC_NOT_BEFORE]
    jl .err_time
    cmp rax, [rsp + XC_NOT_AFTER]
    jg .err_time

    ; Check leaf hostname (if host provided)
    mov rsi, [rsp + 376]
    mov rdx, [rsp + 384]
    test rsi, rsi
    jz .chain_start
    test rdx, rdx
    jz .chain_start
    mov rdi, rsp
    call x509_check_hostname
    test rax, rax
    jnz .ret                    ; -2 hostname mismatch

.chain_start:
    xor r12, r12                ; i = 0
.chain_loop:
    ; Step A: Check cur_xc against all trusted root CAs
    mov r13d, [rel g_trust_count]
    lea r14, [rel g_trust_roots]
    xor r15, r15                ; r = 0
.root_loop:
    cmp r15, r13
    jae .try_next_cert

    ; A1: Exact DER match against trusted root?
    mov rax, [rsp + 360]
    mov eax, [rax + r12*4]      ; cert_lens[i]
    cmp rax, [r14 + TR_DER_LEN]
    jne .chk_root_issuer
    mov rdi, [rsp + 352]
    mov rdi, [rdi + r12*8]
    mov rsi, [r14 + TR_DER_PTR]
    mov rdx, rax
    call mem_cmp
    test rax, rax
    jz .trusted_ok

.chk_root_issuer:
    ; A2: cur_xc.issuer == root.subject?
    mov rax, [rsp + XC_ISSUER_LEN]
    cmp rax, [r14 + TR_SUBJ_LEN]
    jne .root_next
    mov rdi, [rsp + XC_ISSUER_PTR]
    mov rsi, [r14 + TR_SUBJ_PTR]
    mov rdx, rax
    call mem_cmp
    test rax, rax
    jnz .root_next

    ; Verify cur_xc signature using root.spki
    mov rdi, rsp
    mov rsi, [r14 + TR_SPKI_PTR]
    mov rdx, [r14 + TR_SPKI_LEN]
    call x509_verify_cert_sig
    test rax, rax
    jz .trusted_ok
    mov qword [rsp + 400], 1    ; issuer DN matched a root, but signature failed

.root_next:
    add r14, TR_SIZE
    inc r15
    jmp .root_loop

.try_next_cert:
    ; Step B: Verify cur_xc with cert[i+1]
    lea rbx, [r12 + 1]
    cmp rbx, [rsp + 368]
    jae .chain_end_fail

    ; Parse cert[i+1] into next_xc ([rsp + 176])
    mov rax, [rsp + 352]
    mov rdi, [rax + rbx*8]
    mov rcx, [rsp + 360]
    mov esi, [rcx + rbx*4]
    lea rdx, [rsp + 176]
    call x509_parse_cert
    test rax, rax
    jnz .err_asn1

    ; Check intermediate validity window
    mov rax, [rsp + 392]
    cmp rax, [rsp + 176 + XC_NOT_BEFORE]
    jl .err_time
    cmp rax, [rsp + 176 + XC_NOT_AFTER]
    jg .err_time

    ; Reject if intermediate explicitly has basicConstraints cA=FALSE
    cmp dword [rsp + 176 + XC_IS_CA], 0
    je .err_untrusted

    ; Check cur_xc.issuer == next_xc.subject
    mov rax, [rsp + XC_ISSUER_LEN]
    cmp rax, [rsp + 176 + XC_SUBJ_LEN]
    jne .err_untrusted
    mov rdi, [rsp + XC_ISSUER_PTR]
    mov rsi, [rsp + 176 + XC_SUBJ_PTR]
    mov rdx, rax
    call mem_cmp
    test rax, rax
    jnz .err_untrusted

    ; Verify cur_xc signature using next_xc.spki
    mov rdi, rsp
    mov rsi, [rsp + 176 + XC_SPKI_PTR]
    mov rdx, [rsp + 176 + XC_SPKI_LEN]
    call x509_verify_cert_sig
    test rax, rax
    jnz .err_sig

    ; Advance: cur_xc = next_xc, i++
    mov rdi, rsp
    lea rsi, [rsp + 176]
    mov edx, XC_SIZE
    call mem_copy
    mov r12, rbx
    jmp .chain_loop

.chain_end_fail:
    cmp qword [rsp + 400], 0
    jne .err_sig
    jmp .err_untrusted

.trusted_ok:
    xor eax, eax
    jmp .ret
.err_asn1:
    mov rax, -1
    jmp .ret
.err_time:
    mov rax, -3
    jmp .ret
.err_sig:
    mov rax, -4
    jmp .ret
.err_untrusted:
    mov rax, -5
.ret:
    add rsp, 424
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; x509_verify_tls_cert_verify(rdi=leaf_der, rsi=leaf_len, rdx=sig_alg_u16, rcx=sig_ptr, r8=sig_len, r9=th32) -> rax (0 ok, -1 err)
; Verifies RFC 8446 Section 4.4.3 server CertificateVerify signature.
x509_verify_tls_cert_verify:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: leaf_xc[176] + msg130[136] + hash[48] + pad[8] = 368B -> 376B (8+48+376=432=16*27)
    sub rsp, 376
    ; [0..175]   : leaf_xc
    ; [176..311] : msg130 (130 bytes used)
    ; [312..359] : hash (32 or 48 bytes)
    mov r12, rdx                ; sig_alg
    mov r13, rcx                ; sig_ptr
    mov r14, r8                 ; sig_len
    mov r15, r9                 ; th32

    ; Parse leaf DER
    mov rdx, rsp
    call x509_parse_cert
    test rax, rax
    jnz .fail

    ; Build 130-byte RFC 8446 Section 4.4.3 content:
    ;   64 * 0x20 || "TLS 1.3, server CertificateVerify" || 0x00 || th32[32]
    lea rdi, [rsp + 176]
    mov al, 0x20
    mov ecx, 64
    cld
    rep stosb
    lea rdi, [rsp + 176 + 64]
    lea rsi, [rel tls13_cv_ctx]
    mov edx, 34                 ; 33 chars + NUL
    call mem_copy
    lea rdi, [rsp + 176 + 98]
    mov rsi, r15
    mov edx, 32
    call mem_copy

    ; Dispatch on TLS SignatureScheme (uint16)
    cmp r12d, 0x0403            ; ecdsa_secp256r1_sha256
    je .ec_256
    cmp r12d, 0x0503            ; ecdsa_secp384r1_sha384
    je .ec_384
    cmp r12d, 0x0804            ; rsa_pss_rsae_sha256
    je .pss_256
    cmp r12d, 0x0805            ; rsa_pss_rsae_sha384
    je .pss_384
    cmp r12d, 0x0401            ; rsa_pkcs1_sha256
    je .pkcs1_256
    cmp r12d, 0x0501            ; rsa_pkcs1_sha384
    je .pkcs1_384
    jmp .fail

.ec_256:
    cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P256
    jne .fail
    lea rdi, [rsp + 176]
    mov esi, 130
    lea rdx, [rsp + 312]
    call sha256_oneshot
    lea rdi, [rel curve_p256]
    mov rsi, [rsp + XC_KEY_A_PTR]
    lea rdx, [rsp + 312]
    mov ecx, 32
    mov r8,  r13
    mov r9,  r14
    call x509_verify_ecdsa_der
    jmp .ret

.ec_384:
    cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P384
    jne .fail
    lea rdi, [rsp + 176]
    mov esi, 130
    lea rdx, [rsp + 312]
    call sha384_oneshot
    lea rdi, [rel curve_p384]
    mov rsi, [rsp + XC_KEY_A_PTR]
    lea rdx, [rsp + 312]
    mov ecx, 48
    mov r8,  r13
    mov r9,  r14
    call x509_verify_ecdsa_der
    jmp .ret

.pss_256:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    lea rdi, [rsp + 176]
    mov esi, 130
    lea rdx, [rsp + 312]
    call sha256_oneshot
    mov r9d, 32
    jmp .do_pss

.pss_384:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    lea rdi, [rsp + 176]
    mov esi, 130
    lea rdx, [rsp + 312]
    call sha384_oneshot
    mov r9d, 48

.do_pss:
    sub rsp, 16
    mov [rsp + 0], r13
    mov [rsp + 8], r14
    mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    lea r8,  [rsp + 16 + 312]
    call rsa_pss_verify
    add rsp, 16
    jmp .ret

.pkcs1_256:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    lea rdi, [rsp + 176]
    mov esi, 130
    lea rdx, [rsp + 312]
    call sha256_oneshot
    mov r9d, 32
    jmp .do_pkcs1

.pkcs1_384:
    cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    jne .fail
    lea rdi, [rsp + 176]
    mov esi, 130
    lea rdx, [rsp + 312]
    call sha384_oneshot
    mov r9d, 48

.do_pkcs1:
    sub rsp, 16
    mov [rsp + 0], r13
    mov [rsp + 8], r14
    mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    lea r8,  [rsp + 16 + 312]
    call rsa_pkcs1_verify
    add rsp, 16
    jmp .ret

.fail:
    mov rax, -1
.ret:
    add rsp, 376
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
