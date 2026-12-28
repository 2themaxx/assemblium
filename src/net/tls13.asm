; src/net/tls13.asm - Pure x86-64 NASM TLS 1.3 (RFC 8446) & Cryptography Engine
; Implements:
;   - SHA-256 (FIPS 180-4)
;   - HMAC-SHA256 (RFC 2104) & HKDF (RFC 5869, RFC 8446 HKDF-Expand-Label)
;   - X25519 (RFC 7748) using 4x64-bit limbs mod 2^255 - 19
;   - ChaCha20, Poly1305, AEAD_CHACHA20_POLY1305 (RFC 8439)
;   - TLS 1.3 Client (RFC 8446, TLS_CHACHA20_POLY1305_SHA256 + X25519)
; Zero libc, zero external libraries. System V AMD64 ABI.

%include "syscall.inc"
%include "abi.inc"

extern sys_getrandom, sys_write_all, sys_read_full, sys_now_us
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern g_tls_insecure, x509_verify_chain, x509_verify_tls_cert_verify
extern mlkem768_keygen, mlkem768_decaps

section .rodata

; SHA-256 initial hash values H0..H7
align 4
sha256_iv:
    dd 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
    dd 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19

; SHA-256 round constants K[0..63]
align 4
sha256_k:
    dd 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5
    dd 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
    dd 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3
    dd 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
    dd 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc
    dd 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
    dd 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7
    dd 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967
    dd 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13
    dd 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
    dd 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3
    dd 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
    dd 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5
    dd 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
    dd 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208
    dd 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2

; ChaCha20 constant "expand 32-byte k"
align 16
chacha20_sigma:
    dd 0x61707865, 0x3320646e, 0x79622d32, 0x6b206574

; X25519 basepoint u = 9 and curve constant a24 = 121665
align 8
x25519_basepoint:
    dq 9, 0, 0, 0
fe_a24:
    dq 121665, 0, 0, 0

; SHA-256("") = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
sha256_empty:
    db 0xe3, 0xb0, 0xc4, 0x42, 0x98, 0xfc, 0x1c, 0x14
    db 0x9a, 0xfb, 0xf4, 0xc8, 0x99, 0x6f, 0xb9, 0x24
    db 0x27, 0xae, 0x41, 0xe4, 0x64, 0x9b, 0x93, 0x4c
    db 0xa4, 0x95, 0x99, 0x1b, 0x78, 0x52, 0xb8, 0x55

; 32 zero bytes (for HKDF null salt / zero IKM)
zero32:
    times 32 db 0

; RFC 8446 HelloRetryRequest special random value
hrr_random:
    db 0xcf, 0x21, 0xad, 0x74, 0xe5, 0x9a, 0x61, 0x11
    db 0xbe, 0x1d, 0x8c, 0x02, 0x1e, 0x65, 0xb8, 0x91
    db 0xc2, 0xa2, 0x11, 0x16, 0x7a, 0xbb, 0x8c, 0x5e
    db 0x07, 0x9e, 0x09, 0xe2, 0xc8, 0xa8, 0x33, 0x9c

; TLS 1.3 HKDF labels
lbl_tls13_prefix:   db "tls13 "
lbl_derived:        db "derived"
lbl_c_hs_traffic:   db "c hs traffic"
lbl_s_hs_traffic:   db "s hs traffic"
lbl_c_ap_traffic:   db "c ap traffic"
lbl_s_ap_traffic:   db "s ap traffic"
lbl_key:            db "key"
lbl_iv:             db "iv"
lbl_finished:       db "finished"

; Static TLS 1.3 ClientHello extension tail (supported_versions, supported_groups, signature_algorithms, ALPN)
ch_ext_static:
    ; supported_versions (0x002b): TLS 1.3 (0x0304)
    db 0x00, 0x2b, 0x00, 0x03, 0x02, 0x03, 0x04
    ; supported_groups (0x000a): X25519MLKEM768 (0x11ec), x25519 (0x001d)
    db 0x00, 0x0a, 0x00, 0x06, 0x00, 0x04, 0x11, 0xec, 0x00, 0x1d
    ; signature_algorithms (0x000d): 6 verified algorithms (12 bytes)
    db 0x00, 0x0d, 0x00, 0x0e, 0x00, 0x0c
    db 0x04, 0x03               ; ecdsa_secp256r1_sha256
    db 0x05, 0x03               ; ecdsa_secp384r1_sha384
    db 0x08, 0x04               ; rsa_pss_rsae_sha256
    db 0x08, 0x05               ; rsa_pss_rsae_sha384
    db 0x04, 0x01               ; rsa_pkcs1_sha256
    db 0x05, 0x01               ; rsa_pkcs1_sha384
    ; ALPN (0x0010): ["h2", "http/1.1"]
    db 0x00, 0x10, 0x00, 0x0e, 0x00, 0x0c
    db 0x02, 'h', '2'
    db 0x08, 'h', 't', 't', 'p', '/', '1', '.', '1'
CH_EXT_STATIC_LEN equ $ - ch_ext_static

; Middlebox compatibility ChangeCipherSpec record (6 bytes)
tls_ccs_record:
    db 0x14, 0x03, 0x03, 0x00, 0x01, 0x01

; CloseNotify alert payload (level=warning(1), desc=close_notify(0))
tls_close_alert:
    db 0x01, 0x00

section .text

; Public exports
global sha256_init, sha256_update, sha256_final, sha256_oneshot
global hmac_sha256, hkdf_extract, hkdf_expand, hkdf_expand_label
global x25519_scalarmult, x25519_base
global chacha20_block, chacha20_xor, poly1305_mac
global aead_chacha20_poly1305_encrypt, aead_chacha20_poly1305_decrypt
global tls_connect, tls_write, tls_read, tls_close


; ============================================================================
; SECTION 1: SHA-256 (FIPS 180-4)
; Context layout (112 bytes):
;   [0..31]   : uint32 H[8]
;   [32..39]  : uint64 total_bytes
;   [40..103] : uint8  buf[64]
;   [104..107]: uint32 buflen (0..63)
; ============================================================================

; sha256_init(rdi=ctx)
sha256_init:
    lea rsi, [rel sha256_iv]
    mov ecx, 8
.copy_iv:
    mov eax, [rsi]
    mov [rdi], eax
    add rsi, 4
    add rdi, 4
    dec ecx
    jnz .copy_iv
    mov qword [rdi], 0          ; total_bytes = 0 (at ctx + 32)
    mov dword [rdi + 72], 0     ; buflen = 0 (at ctx + 104)
    ret

; Internal: sha256_compress(rdi=state_ptr, rsi=block64_ptr)
sha256_compress:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 264                ; W[64] (256B) + saved state_ptr (8B)
    mov [rsp + 256], rdi

    ; Load W[0..15] (big-endian -> host)
    xor ecx, ecx
.load_w:
    mov eax, [rsi + rcx*4]
    bswap eax
    mov [rsp + rcx*4], eax
    inc ecx
    cmp ecx, 16
    jb .load_w

    ; Expand W[16..63]
.expand_w:
    ; s0 = ror(W[i-15],7) ^ ror(W[i-15],18) ^ shr(W[i-15],3)
    mov eax, [rsp + rcx*4 - 60]
    mov edx, eax
    mov ebx, eax
    ror eax, 7
    ror edx, 18
    shr ebx, 3
    xor eax, edx
    xor eax, ebx                ; eax = s0

    ; s1 = ror(W[i-2],17) ^ ror(W[i-2],19) ^ shr(W[i-2],10)
    mov edx, [rsp + rcx*4 - 8]
    mov ebx, edx
    mov ebp, edx
    ror edx, 17
    ror ebx, 19
    shr ebp, 10
    xor edx, ebx
    xor edx, ebp                ; edx = s1

    add eax, [rsp + rcx*4 - 64] ; + W[i-16]
    add eax, [rsp + rcx*4 - 28] ; + W[i-7]
    add eax, edx                ; + s1
    mov [rsp + rcx*4], eax
    inc ecx
    cmp ecx, 64
    jb .expand_w

    ; Working variables: r8d=a, r9d=b, r10d=c, r11d=d, r12d=e, r13d=f, r14d=g, r15d=h
    mov r8d,  [rdi + 0]
    mov r9d,  [rdi + 4]
    mov r10d, [rdi + 8]
    mov r11d, [rdi + 12]
    mov r12d, [rdi + 16]
    mov r13d, [rdi + 20]
    mov r14d, [rdi + 24]
    mov r15d, [rdi + 28]

    lea rbp, [rel sha256_k]
    xor ecx, ecx
.round:
    ; S1 = ror(e,6) ^ ror(e,11) ^ ror(e,25)
    mov eax, r12d
    mov edx, r12d
    mov ebx, r12d
    ror eax, 6
    ror edx, 11
    ror ebx, 25
    xor eax, edx
    xor eax, ebx

    ; ch = ((f ^ g) & e) ^ g
    mov edx, r13d
    xor edx, r14d
    and edx, r12d
    xor edx, r14d

    ; temp1 (ebx) = h + S1 + ch + K[i] + W[i]
    lea ebx, [r15d + eax]
    add ebx, edx
    add ebx, [rbp + rcx*4]
    add ebx, [rsp + rcx*4]

    ; S0 = ror(a,2) ^ ror(a,13) ^ ror(a,22)
    mov eax, r8d
    mov edx, r8d
    mov esi, r8d
    ror eax, 2
    ror edx, 13
    ror esi, 22
    xor eax, edx
    xor eax, esi

    ; maj = (a & b) | (c & (a | b))
    mov edx, r8d
    or  edx, r9d
    and edx, r10d
    mov esi, r8d
    and esi, r9d
    or  edx, esi

    ; temp2 (eax) = S0 + maj
    add eax, edx

    ; Shift registers
    mov r15d, r14d              ; h = g
    mov r14d, r13d              ; g = f
    mov r13d, r12d              ; f = e
    lea r12d, [r11d + ebx]      ; e = d + temp1
    mov r11d, r10d              ; d = c
    mov r10d, r9d               ; c = b
    mov r9d,  r8d               ; b = a
    lea r8d,  [ebx + eax]       ; a = temp1 + temp2

    inc ecx
    cmp ecx, 64
    jb .round

    ; Add back to state
    mov rdi, [rsp + 256]
    add [rdi + 0],  r8d
    add [rdi + 4],  r9d
    add [rdi + 8],  r10d
    add [rdi + 12], r11d
    add [rdi + 16], r12d
    add [rdi + 20], r13d
    add [rdi + 24], r14d
    add [rdi + 28], r15d

    add rsp, 264
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; sha256_update(rdi=ctx, rsi=data, rdx=len)
sha256_update:
    test rdx, rdx
    jz .ret_fast
    push rbx
    push r12
    push r13
    mov rbx, rdi                ; ctx
    mov r12, rsi                ; data
    mov r13, rdx                ; len
    add [rbx + 32], r13         ; total_bytes += len

    ; If partial buffer has bytes, fill to 64 first
    mov eax, [rbx + 104]        ; buflen
    test eax, eax
    jz .full_blocks
    mov ecx, 64
    sub ecx, eax                ; space = 64 - buflen
    cmp r13, rcx
    jb .copy_tail
    ; Fill buffer to 64 and compress
    lea rdi, [rbx + 40 + rax]
    mov rsi, r12
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    add r12, rcx
    sub r13, rcx
    mov dword [rbx + 104], 0
    mov rdi, rbx
    lea rsi, [rbx + 40]
    call sha256_compress

.full_blocks:
    cmp r13, 64
    jb .copy_tail
    mov rdi, rbx
    mov rsi, r12
    call sha256_compress
    add r12, 64
    sub r13, 64
    jmp .full_blocks

.copy_tail:
    test r13, r13
    jz .done
    mov eax, [rbx + 104]
    lea rdi, [rbx + 40 + rax]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    add [rbx + 104], r13d
.done:
    pop r13
    pop r12
    pop rbx
.ret_fast:
    ret

; sha256_final(rdi=ctx, rsi=out32)
sha256_final:
    push rbx
    push r12
    sub rsp, 8                  ; 16B stack align
    mov rbx, rdi                ; ctx
    mov r12, rsi                ; out32

    mov eax, [rbx + 104]        ; buflen
    mov byte [rbx + 40 + rax], 0x80
    inc eax
    cmp eax, 56
    jbe .pad_zero
    ; Zero to 64 and compress
    lea rdi, [rbx + 40 + rax]
    mov esi, 64
    sub esi, eax
    call mem_zero
    mov rdi, rbx
    lea rsi, [rbx + 40]
    call sha256_compress
    xor eax, eax
.pad_zero:
    lea rdi, [rbx + 40 + rax]
    mov esi, 56
    sub esi, eax
    call mem_zero

    ; Append bit length (big-endian 64-bit)
    mov rax, [rbx + 32]
    shl rax, 3
    bswap rax
    mov [rbx + 40 + 56], rax

    mov rdi, rbx
    lea rsi, [rbx + 40]
    call sha256_compress

    ; Serialize H[0..7] big-endian to out32
    xor ecx, ecx
.out_loop:
    mov eax, [rbx + rcx*4]
    bswap eax
    mov [r12 + rcx*4], eax
    inc ecx
    cmp ecx, 8
    jb .out_loop

    add rsp, 8
    pop r12
    pop rbx
    ret

; sha256_oneshot(rdi=data, rsi=len, rdx=out32)
sha256_oneshot:
    push rbx
    push r12
    push r13
    sub rsp, SHA256_CTX_SIZE    ; 112B (aligned since 3 pushes + 112 = 136 -> wait: 8 + 24 + 112 = 144 = 16*9!)
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rdi, rsp
    call sha256_init
    mov rdi, rsp
    mov rsi, rbx
    mov rdx, r12
    call sha256_update
    mov rdi, rsp
    mov rsi, r13
    call sha256_final
    add rsp, SHA256_CTX_SIZE
    pop r13
    pop r12
    pop rbx
    ret

; Internal: sha256_snapshot(rdi=ctx, rsi=out32) - hashes copy of ctx without mutating ctx
sha256_snapshot:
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


; ============================================================================
; SECTION 2: HMAC-SHA256 & HKDF (RFC 2104, RFC 5869, RFC 8446)
; ============================================================================

; hmac_sha256(rdi=key, rsi=key_len, rdx=data, rcx=data_len, r8=out32)
hmac_sha256:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 208                ; [0..63] k_pad, [64..175] sha_ctx, [176..207] inner_hash
    mov r12, rdi                ; key
    mov r13, rsi                ; key_len
    mov r14, rdx                ; data
    mov r15, rcx                ; data_len
    mov rbx, r8                 ; out32

    ; Zero k_pad[64]
    mov rdi, rsp
    mov esi, 64
    call mem_zero

    ; If key_len > 64: k_pad = SHA256(key), else copy key
    cmp r13, 64
    jbe .key_short
    mov rdi, r12
    mov rsi, r13
    mov rdx, rsp
    call sha256_oneshot
    jmp .xor_ipad
.key_short:
    mov rdi, rsp
    mov rsi, r12
    mov rdx, r13
    call mem_copy

.xor_ipad:
    mov rax, 0x3636363636363636
    xor ecx, ecx
.ipad_loop:
    xor [rsp + rcx*8], rax
    inc ecx
    cmp ecx, 8
    jb .ipad_loop

    ; inner = SHA256(k_ipad || data)
    lea rdi, [rsp + 64]
    call sha256_init
    lea rdi, [rsp + 64]
    mov rsi, rsp
    mov edx, 64
    call sha256_update
    lea rdi, [rsp + 64]
    mov rsi, r14
    mov rdx, r15
    call sha256_update
    lea rdi, [rsp + 64]
    lea rsi, [rsp + 176]
    call sha256_final

    ; Switch k_pad from ipad (0x36) to opad (0x5c): XOR with 0x6a
    mov rax, 0x6a6a6a6a6a6a6a6a
    xor ecx, ecx
.opad_loop:
    xor [rsp + rcx*8], rax
    inc ecx
    cmp ecx, 8
    jb .opad_loop

    ; out32 = SHA256(k_opad || inner)
    lea rdi, [rsp + 64]
    call sha256_init
    lea rdi, [rsp + 64]
    mov rsi, rsp
    mov edx, 64
    call sha256_update
    lea rdi, [rsp + 64]
    lea rsi, [rsp + 176]
    mov edx, 32
    call sha256_update
    lea rdi, [rsp + 64]
    mov rsi, rbx
    call sha256_final

    add rsp, 208
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; hkdf_extract(rdi=salt, rsi=salt_len, rdx=ikm, rcx=ikm_len, r8=out_prk32)
hkdf_extract:
    test rdi, rdi
    jz .use_zero
    test rsi, rsi
    jnz hmac_sha256
.use_zero:
    lea rdi, [rel zero32]
    mov esi, 32
    jmp hmac_sha256

; hkdf_expand(rdi=prk32, rsi=info, rdx=info_len, rcx=out, r8=out_len)
; Streaming HMAC per block T(i) = HMAC(prk, T(i-1) || info || byte(i))
hkdf_expand:
    test r8, r8
    jz .ret_fast
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout (320 bytes; 8+48+320 = 376? Wait: 6 pushes = 48B, +8 ret = 56B -> need 328B for 16B align!)
    sub rsp, 328
    ; [rsp + 0..63]   : k_ipad[64]
    ; [rsp + 64..127] : k_opad[64]
    ; [rsp + 128..239]: sha_ctx[112]
    ; [rsp + 240..271]: t_block[32]
    ; [rsp + 272..303]: inner_hash[32]
    ; [rsp + 304]     : counter byte (1..255)
    ; [rsp + 312]     : out_ptr
    ; [rsp + 320]     : out_rem

    mov r12, rsi                ; info
    mov r13, rdx                ; info_len
    mov [rsp + 312], rcx        ; out_ptr
    mov [rsp + 320], r8         ; out_rem
    mov rbx, rdi                ; prk32

    ; Prepare k_ipad and k_opad from 32-byte PRK
    mov rdi, rsp
    mov esi, 128
    call mem_zero
    mov rdi, rsp
    mov rsi, rbx
    mov edx, 32
    call mem_copy
    lea rdi, [rsp + 64]
    mov rsi, rbx
    mov edx, 32
    call mem_copy

    mov rax, 0x3636363636363636
    mov rdx, 0x5c5c5c5c5c5c5c5c
    xor ecx, ecx
.prep_pads:
    xor [rsp + rcx*8], rax
    xor [rsp + 64 + rcx*8], rdx
    inc ecx
    cmp ecx, 8
    jb .prep_pads

    mov r14d, 1                 ; counter i = 1
.block_loop:
    mov r15, [rsp + 320]
    test r15, r15
    jz .done

    ; Inner SHA256(k_ipad || (i>1 ? t_block : "") || info || byte(i))
    lea rdi, [rsp + 128]
    call sha256_init
    lea rdi, [rsp + 128]
    mov rsi, rsp
    mov edx, 64
    call sha256_update
    cmp r14d, 1
    je .skip_tprev
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 240]
    mov edx, 32
    call sha256_update
.skip_tprev:
    lea rdi, [rsp + 128]
    mov rsi, r12
    mov rdx, r13
    call sha256_update
    mov [rsp + 304], r14b
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 304]
    mov edx, 1
    call sha256_update
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 272]
    call sha256_final

    ; Outer SHA256(k_opad || inner_hash) -> t_block
    lea rdi, [rsp + 128]
    call sha256_init
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 64]
    mov edx, 64
    call sha256_update
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 272]
    mov edx, 32
    call sha256_update
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 240]
    call sha256_final

    ; Copy min(32, out_rem) bytes to out_ptr
    mov rdx, [rsp + 320]
    cmp rdx, 32
    jbe .copy_out
    mov edx, 32
.copy_out:
    mov rdi, [rsp + 312]
    lea rsi, [rsp + 240]
    push rdx
    call mem_copy
    pop rdx
    add [rsp + 312], rdx
    sub [rsp + 320], rdx
    inc r14d
    jmp .block_loop

.done:
    add rsp, 328
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_fast:
    ret

; hkdf_expand_label(rdi=secret32, rsi=label, rdx=label_len, rcx=context, r8=context_len, r9=out, [rsp+8]=out_len)
; RFC 8446 Section 7.1 HkdfLabel format. 7th arg out_len is on stack at [rbp+16].
hkdf_expand_label:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 536                ; 528B HkdfLabel buf + 8B align (push rbp + 5 regs = 48B + 8 ret = 56B; +536 = 592 = 16*37)

    mov r12, rdi                ; secret32
    mov r13, r9                 ; out
    mov r14, [rbp + 16]         ; out_len (7th arg)
    mov rbx, rcx                ; context
    mov r15, r8                 ; context_len

    ; Header: uint16 BE out_len, uint8 (6 + label_len), "tls13 "
    mov eax, r14d
    shr eax, 8
    mov [rsp + 0], al
    mov [rsp + 1], r14b
    lea eax, [edx + 6]
    mov [rsp + 2], al

    ; Copy "tls13 " (6 bytes)
    mov eax, [rel lbl_tls13_prefix]
    mov [rsp + 3], eax
    mov ax, [rel lbl_tls13_prefix + 4]
    mov [rsp + 7], ax

    ; Copy label
    push rdx
    lea rdi, [rsp + 17]         ; +8 from push rdx -> rsp_orig + 9
    mov rdx, [rsp]
    call mem_copy
    pop rdx                     ; label_len

    ; Write context_len and copy context
    lea rcx, [rdx + 9]
    mov [rsp + rcx], r15b
    inc rcx
    push rcx
    lea rdi, [rsp + 8 + rcx]
    mov rsi, rbx
    mov rdx, r15
    call mem_copy
    pop rcx
    add rcx, r15                ; total info_len = 10 + label_len + context_len

    ; Call hkdf_expand(secret32, buf, info_len, out, out_len)
    mov rdi, r12
    mov rsi, rsp
    mov rdx, rcx
    mov rcx, r13
    mov r8, r14
    call hkdf_expand

    add rsp, 536
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


; ============================================================================
; SECTION 3: X25519 (RFC 7748) - Field Arithmetic mod p = 2^255 - 19
; Representation: 4 x uint64 little-endian limbs in [0, 2^256 - 1]
; Reduction identity: 2^256 == 38 (mod p)
; ============================================================================

; fe_add(rdi=out, rsi=a, rdx=b)
fe_add:
    mov r8,  [rsi + 0]
    mov r9,  [rsi + 8]
    mov r10, [rsi + 16]
    mov r11, [rsi + 24]
    add r8,  [rdx + 0]
    adc r9,  [rdx + 8]
    adc r10, [rdx + 16]
    adc r11, [rdx + 24]
    mov eax, 38
    mov ecx, 0                  ; mov preserves CF!
    cmovnc rax, rcx
    add r8,  rax
    adc r9,  0
    adc r10, 0
    adc r11, 0
    mov eax, 38
    cmovnc rax, rcx
    add r8,  rax                ; guaranteed no carry
    mov [rdi + 0],  r8
    mov [rdi + 8],  r9
    mov [rdi + 16], r10
    mov [rdi + 24], r11
    ret

; fe_sub(rdi=out, rsi=a, rdx=b)
fe_sub:
    mov r8,  [rsi + 0]
    mov r9,  [rsi + 8]
    mov r10, [rsi + 16]
    mov r11, [rsi + 24]
    sub r8,  [rdx + 0]
    sbb r9,  [rdx + 8]
    sbb r10, [rdx + 16]
    sbb r11, [rdx + 24]
    mov eax, 38
    mov ecx, 0                  ; mov preserves CF!
    cmovnc rax, rcx
    sub r8,  rax
    sbb r9,  0
    sbb r10, 0
    sbb r11, 0
    mov eax, 38
    cmovnc rax, rcx
    sub r8,  rax                ; guaranteed no borrow
    mov [rdi + 0],  r8
    mov [rdi + 8],  r9
    mov [rdi + 16], r10
    mov [rdi + 24], r11
    ret

; fe_mul(rdi=out, rsi=a, rdx=b) - 256x256->512 multiply + fold mod 2^255-19
fe_mul:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; [rsp+0..63] t[8], [rsp+64] out
    mov [rsp + 64], rdi
    mov r14, rsi                ; a
    mov r15, rdx                ; b

    ; Zero t[0..7]
    xor eax, eax
    mov [rsp + 0],  rax
    mov [rsp + 8],  rax
    mov [rsp + 16], rax
    mov [rsp + 24], rax
    mov [rsp + 32], rax
    mov [rsp + 40], rax
    mov [rsp + 48], rax
    mov [rsp + 56], rax

    ; Schoolbook 4x4 multiply: for i = 0..3, accumulate a[i] * b[0..3] into t[i..i+4]
    xor ecx, ecx
.mul_i:
    mov rbp, [r14 + rcx*8]      ; a[i]
    xor r8d, r8d                ; carry = 0
    xor ebx, ebx                ; j = 0
.mul_j:
    mov rax, rbp
    mul qword [r15 + rbx*8]     ; rdx:rax = a[i] * b[j]
    lea r9, [rcx + rbx]
    add rax, [rsp + r9*8]
    adc rdx, 0
    add rax, r8
    adc rdx, 0
    mov [rsp + r9*8], rax
    mov r8, rdx
    inc ebx
    cmp ebx, 4
    jb .mul_j
    lea r9, [rcx + 4]
    mov [rsp + r9*8], r8
    inc ecx
    cmp ecx, 4
    jb .mul_i

    ; Fold t[4..7] * 38 into t[0..3], tracking top carry in r12
    mov r8,  [rsp + 0]
    mov r9,  [rsp + 8]
    mov r10, [rsp + 16]
    mov r11, [rsp + 24]
    mov ebx, 38

    ; t[4] * 38 -> add to (r8, r9, r10, r11, r12)
    mov rax, [rsp + 32]
    mul rbx
    xor r12d, r12d
    add r8,  rax
    adc r9,  rdx
    adc r10, 0
    adc r11, 0
    adc r12, 0

    ; t[5] * 38 -> add to (r9, r10, r11, r12)
    mov rax, [rsp + 40]
    mul rbx
    add r9,  rax
    adc r10, rdx
    adc r11, 0
    adc r12, 0

    ; t[6] * 38 -> add to (r10, r11, r12)
    mov rax, [rsp + 48]
    mul rbx
    add r10, rax
    adc r11, rdx
    adc r12, 0

    ; t[7] * 38 -> add to (r11, r12)
    mov rax, [rsp + 56]
    mul rbx
    add r11, rax
    adc r12, rdx

    ; Fold r12 * 38 into (r8..r11); r12 <= 38 so r12*38 <= 1444
    imul r12, r12, 38
    add r8,  r12
    adc r9,  0
    adc r10, 0
    adc r11, 0
    ; Final carry (0 or 1): if carry, r8..r11 < 1444 so +38 cannot carry
    mov eax, 38
    mov ecx, 0                  ; mov preserves CF!
    cmovnc rax, rcx
    add r8,  rax

    mov rdi, [rsp + 64]
    mov [rdi + 0],  r8
    mov [rdi + 8],  r9
    mov [rdi + 16], r10
    mov [rdi + 24], r11

    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; fe_sq(rdi=out, rsi=a)
fe_sq:
    mov rdx, rsi
    jmp fe_mul

; fe_reduce(rdi=a) - canonical constant-time reduction mod 2^255 - 19
fe_reduce:
    mov r8,  [rdi + 0]
    mov r9,  [rdi + 8]
    mov r10, [rdi + 16]
    mov r11, [rdi + 24]

    ; Step 1: fold bit 255 (top bit of r11) * 19 into r8..r11
    mov rax, r11
    shr rax, 63
    imul rax, rax, 19
    btr r11, 63                 ; clear bit 63
    add r8,  rax
    adc r9,  0
    adc r10, 0
    adc r11, 0                  ; now a <= 2^255 + 18

    ; Step 2: t = a + 19; if bit 255 of t is 1, replace a with (t & (2^255 - 1))
    mov rax, r8
    mov rcx, r9
    mov rdx, r10
    mov rsi, r11
    add rax, 19
    adc rcx, 0
    adc rdx, 0
    adc rsi, 0
    bt  rsi, 63                 ; CF = 1 iff a >= 2^255 - 19
    btr rsi, 63
    cmovc r8,  rax
    cmovc r9,  rcx
    cmovc r10, rdx
    cmovc r11, rsi

    mov [rdi + 0],  r8
    mov [rdi + 8],  r9
    mov [rdi + 16], r10
    mov [rdi + 24], r11
    ret

; fe_cswap(rdi=swap_bit, rsi=a, rdx=b) - constant-time conditional swap of 32B elements
fe_cswap:
    neg rdi                     ; 0 -> 0, 1 -> -1 (all ones mask)
    xor ecx, ecx
.loop:
    mov rax, [rsi + rcx*8]
    mov r8,  [rdx + rcx*8]
    mov r9,  rax
    xor r9,  r8
    and r9,  rdi
    xor rax, r9
    xor r8,  r9
    mov [rsi + rcx*8], rax
    mov [rdx + rcx*8], r8
    inc ecx
    cmp ecx, 4
    jb .loop
    ret

; fe_inv(rdi=out, rsi=z) - compute z^(p-2) mod p, p-2 = 2^255 - 21 (only bits 2 and 4 are 0)
fe_inv:
    push rbx
    push r12
    push r13
    sub rsp, 64                 ; [0..31] res, [32..63] z_copy
    mov r12, rdi                ; out
    ; Copy z in case out == z
    mov rdi, rsp
    mov rdx, 32
    call mem_copy               ; res = z
    lea rdi, [rsp + 32]
    mov rsi, rsp
    mov edx, 32
    call mem_copy               ; z_copy = z

    mov ebx, 253                ; bits 253 down to 0
.inv_loop:
    mov rdi, rsp
    mov rsi, rsp
    call fe_sq
    cmp ebx, 4
    je .skip_mul
    cmp ebx, 2
    je .skip_mul
    mov rdi, rsp
    mov rsi, rsp
    lea rdx, [rsp + 32]
    call fe_mul
.skip_mul:
    dec ebx
    jns .inv_loop

    mov rdi, r12
    mov rsi, rsp
    mov edx, 32
    call mem_copy

    add rsp, 64
    pop r13
    pop r12
    pop rbx
    ret

; x25519_scalarmult(rdi=out32, rsi=scalar32, rdx=u_coord32)
x25519_scalarmult:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack slots (15 * 32 = 480 bytes + 16 = 496; 8+48+496 = 552? Wait: 6 pushes = 48B + 8 = 56B; +488 = 544 = 16*34)
    sub rsp, 488
    ; [rsp + 0]   : k[32]
    ; [rsp + 32]  : x_1[32]
    ; [rsp + 64]  : x_2[32]
    ; [rsp + 96]  : z_2[32]
    ; [rsp + 128] : x_3[32]
    ; [rsp + 160] : z_3[32]
    ; [rsp + 192] : A[32]
    ; [rsp + 224] : AA[32]
    ; [rsp + 256] : B[32]
    ; [rsp + 288] : BB[32]
    ; [rsp + 320] : E[32]
    ; [rsp + 352] : C[32]
    ; [rsp + 384] : D[32]
    ; [rsp + 416] : DA[32]
    ; [rsp + 448] : CB[32]
    ; [rsp + 480] : out32

    mov [rsp + 480], rdi
    mov r12, rdx                ; u_coord32

    ; Copy and clamp scalar k
    mov rdi, rsp
    mov edx, 32
    call mem_copy
    and byte [rsp + 0],  248
    and byte [rsp + 31], 127
    or  byte [rsp + 31], 64

    ; Copy u_coord to x_1 and clear bit 255
    lea rdi, [rsp + 32]
    mov rsi, r12
    mov edx, 32
    call mem_copy
    and byte [rsp + 32 + 31], 127

    ; x_2 = 1, z_2 = 0, x_3 = x_1, z_3 = 1
    lea rdi, [rsp + 64]
    mov esi, 128
    call mem_zero
    mov qword [rsp + 64], 1     ; x_2 = 1
    mov qword [rsp + 160], 1    ; z_3 = 1
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 32]
    mov edx, 32
    call mem_copy               ; x_3 = x_1

    xor r14d, r14d              ; swap = 0
    mov r15d, 254               ; t = 254 down to 0

.ladder:
    ; k_t = (k[t >> 3] >> (t & 7)) & 1
    mov eax, r15d
    shr eax, 3
    movzx r13d, byte [rsp + rax]
    mov ecx, r15d
    and ecx, 7
    shr r13d, cl
    and r13d, 1                 ; r13d = k_t

    xor r14d, r13d              ; swap ^= k_t
    mov rdi, r14
    lea rsi, [rsp + 64]
    lea rdx, [rsp + 128]
    call fe_cswap
    mov rdi, r14
    lea rsi, [rsp + 96]
    lea rdx, [rsp + 160]
    call fe_cswap
    mov r14d, r13d              ; swap = k_t

    ; A = x_2 + z_2
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 64]
    lea rdx, [rsp + 96]
    call fe_add
    ; AA = A^2
    lea rdi, [rsp + 224]
    lea rsi, [rsp + 192]
    call fe_sq
    ; B = x_2 - z_2
    lea rdi, [rsp + 256]
    lea rsi, [rsp + 64]
    lea rdx, [rsp + 96]
    call fe_sub
    ; BB = B^2
    lea rdi, [rsp + 288]
    lea rsi, [rsp + 256]
    call fe_sq
    ; E = AA - BB
    lea rdi, [rsp + 320]
    lea rsi, [rsp + 224]
    lea rdx, [rsp + 288]
    call fe_sub
    ; C = x_3 + z_3
    lea rdi, [rsp + 352]
    lea rsi, [rsp + 128]
    lea rdx, [rsp + 160]
    call fe_add
    ; D = x_3 - z_3
    lea rdi, [rsp + 384]
    lea rsi, [rsp + 128]
    lea rdx, [rsp + 160]
    call fe_sub
    ; DA = D * A
    lea rdi, [rsp + 416]
    lea rsi, [rsp + 384]
    lea rdx, [rsp + 192]
    call fe_mul
    ; CB = C * B
    lea rdi, [rsp + 448]
    lea rsi, [rsp + 352]
    lea rdx, [rsp + 256]
    call fe_mul
    ; x_3 = (DA + CB)^2  (use A as temp)
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 416]
    lea rdx, [rsp + 448]
    call fe_add
    lea rdi, [rsp + 128]
    lea rsi, [rsp + 192]
    call fe_sq
    ; z_3 = x_1 * (DA - CB)^2  (use A, B as temp)
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 416]
    lea rdx, [rsp + 448]
    call fe_sub
    lea rdi, [rsp + 256]
    lea rsi, [rsp + 192]
    call fe_sq
    lea rdi, [rsp + 160]
    lea rsi, [rsp + 32]
    lea rdx, [rsp + 256]
    call fe_mul
    ; x_2 = AA * BB
    lea rdi, [rsp + 64]
    lea rsi, [rsp + 224]
    lea rdx, [rsp + 288]
    call fe_mul
    ; z_2 = E * (AA + a24 * E)  (use A, B as temp)
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 320]
    lea rdx, [rel fe_a24]
    call fe_mul
    lea rdi, [rsp + 256]
    lea rsi, [rsp + 224]
    lea rdx, [rsp + 192]
    call fe_add
    lea rdi, [rsp + 96]
    lea rsi, [rsp + 320]
    lea rdx, [rsp + 256]
    call fe_mul

    dec r15d
    jns .ladder

    ; Final conditional swap
    mov rdi, r14
    lea rsi, [rsp + 64]
    lea rdx, [rsp + 128]
    call fe_cswap
    mov rdi, r14
    lea rsi, [rsp + 96]
    lea rdx, [rsp + 160]
    call fe_cswap

    ; out = x_2 * z_2^(p-2), then canonical reduce
    lea rdi, [rsp + 192]
    lea rsi, [rsp + 96]
    call fe_inv
    mov rdi, [rsp + 480]
    lea rsi, [rsp + 64]
    lea rdx, [rsp + 192]
    call fe_mul
    mov rdi, [rsp + 480]
    call fe_reduce

    add rsp, 488
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; x25519_base(rdi=out32, rsi=scalar32)
x25519_base:
    lea rdx, [rel x25519_basepoint]
    jmp x25519_scalarmult


; ============================================================================
; SECTION 4: ChaCha20, Poly1305 & AEAD_CHACHA20_POLY1305 (RFC 8439)
; ============================================================================

; chacha20_block(rdi=key32, rsi=counter_u32, rdx=nonce12, rcx=out64)
; SSE2 4-lane vectorized ChaCha20 block function.
; Leaves the 64-byte keystream in xmm0..xmm3 as well as storing it to [rcx].
chacha20_block:
    ; Load 4x4 state matrix into xmm0..xmm3
    movdqa xmm0, [rel chacha20_sigma]
    movdqu xmm1, [rdi]
    movdqu xmm2, [rdi + 16]
    movd   xmm3, esi
    movd   xmm8, [rdx]
    movq   xmm9, [rdx + 4]
    punpckldq  xmm3, xmm8
    punpcklqdq xmm3, xmm9

    ; Save initial state in xmm4..xmm7
    movdqa xmm4, xmm0
    movdqa xmm5, xmm1
    movdqa xmm6, xmm2
    movdqa xmm7, xmm3

    ; 10 double rounds (20 rounds)
    mov eax, 10
.rounds:
    call .qr                    ; Column round
    pshufd xmm1, xmm1, 0x39     ; Diagonal align: rotl1, rot2, rotr1
    pshufd xmm2, xmm2, 0x4E
    pshufd xmm3, xmm3, 0x93
    call .qr                    ; Diagonal round
    pshufd xmm1, xmm1, 0x93     ; Un-align back to columns
    pshufd xmm2, xmm2, 0x4E
    pshufd xmm3, xmm3, 0x39
    dec eax
    jnz .rounds

    ; Add initial state and store 64 bytes
    paddd  xmm0, xmm4
    paddd  xmm1, xmm5
    paddd  xmm2, xmm6
    paddd  xmm3, xmm7

    movdqu [rcx],      xmm0
    movdqu [rcx + 16], xmm1
    movdqu [rcx + 32], xmm2
    movdqu [rcx + 48], xmm3
    ret

.qr:
    ; 4 parallel quarter-rounds on (xmm0, xmm1, xmm2, xmm3), scratch xmm8
    paddd   xmm0, xmm1
    pxor    xmm3, xmm0
    pshuflw xmm3, xmm3, 0xB1    ; rotl32(d, 16)
    pshufhw xmm3, xmm3, 0xB1

    paddd   xmm2, xmm3
    pxor    xmm1, xmm2
    movdqa  xmm8, xmm1
    pslld   xmm1, 12            ; rotl32(b, 12)
    psrld   xmm8, 20
    por     xmm1, xmm8

    paddd   xmm0, xmm1
    pxor    xmm3, xmm0
    movdqa  xmm8, xmm3
    pslld   xmm3, 8             ; rotl32(d, 8)
    psrld   xmm8, 24
    por     xmm3, xmm8

    paddd   xmm2, xmm3
    pxor    xmm1, xmm2
    movdqa  xmm8, xmm1
    pslld   xmm1, 7             ; rotl32(b, 7)
    psrld   xmm8, 25
    por     xmm1, xmm8
    ret

; chacha20_xor(rdi=key32, rsi=counter_u32, rdx=nonce12, rcx=in_buf, r8=out_buf, r9=len)
; Safe for in-place encryption (in_buf == out_buf).
chacha20_xor:
    test r9, r9
    jz .ret_fast
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; [0..63] keystream (6 pushes + 8 + 72 = 128, 16B aligned)
    mov r12, rdi                ; key32
    mov ebx, esi                ; counter_u32
    mov rbp, rdx                ; nonce12
    mov r13, rcx                ; in_buf
    mov r14, r8                 ; out_buf
    mov r15, r9                 ; rem len

.blk_loop:
    test r15, r15
    jz .done
    mov rdi, r12
    mov esi, ebx
    mov rdx, rbp
    mov rcx, rsp
    call chacha20_block
    inc ebx

    cmp r15, 64
    jb .tail_xor
    movdqu xmm4, [r13]
    movdqu xmm5, [r13 + 16]
    movdqu xmm6, [r13 + 32]
    movdqu xmm7, [r13 + 48]
    pxor   xmm0, xmm4
    pxor   xmm1, xmm5
    pxor   xmm2, xmm6
    pxor   xmm3, xmm7
    movdqu [r14],      xmm0
    movdqu [r14 + 16], xmm1
    movdqu [r14 + 32], xmm2
    movdqu [r14 + 48], xmm3
    add r13, 64
    add r14, 64
    sub r15, 64
    jmp .blk_loop

.tail_xor:
    xor edx, edx
.xb_loop:
    mov al, [r13 + rdx]
    xor al, [rsp + rdx]
    mov [r14 + rdx], al
    inc rdx
    cmp rdx, r15
    jb .xb_loop

.done:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
.ret_fast:
    ret

; ----------------------------------------------------------------------------
; Poly1305 (RFC 8439) - 3x64-bit limbs mod 2^130 - 5
; Internal state struct on stack (40 bytes):
;   [0]  h0, [8]  h1, [16] h2  (accumulator, invariant h2 <= 4)
;   [24] r0, [32] r1           (clamped r)
; ----------------------------------------------------------------------------

; Internal: poly1305_init_state(rdi=st40, rsi=key32)
poly1305_init_state:
    xor eax, eax
    mov [rdi + 0],  rax
    mov [rdi + 8],  rax
    mov [rdi + 16], rax
    mov rax, 0x0ffffffc0fffffff
    and rax, [rsi + 0]
    mov [rdi + 24], rax
    mov rax, 0x0ffffffc0ffffffc
    and rax, [rsi + 8]
    mov [rdi + 32], rax
    ret

; Internal: poly1305_block(rdi=st40, rsi=blk_ptr, rdx=blk_len_1_to_16)
; Adds (blk || 0x01) to h and multiplies by r mod (2^130 - 5).
poly1305_block:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; 24-byte zero-padded block buffer

    ; Build 24-byte padded block with trailing 0x01 byte
    xor eax, eax
    mov [rsp + 0],  rax
    mov [rsp + 8],  rax
    mov [rsp + 16], rax
    xor ecx, ecx
.copy_b:
    cmp rcx, rdx
    jae .set_one
    mov al, [rsi + rcx]
    mov [rsp + rcx], al
    inc rcx
    jmp .copy_b
.set_one:
    mov byte [rsp + rdx], 1

    ; h += blk
    mov r8,  [rdi + 0]
    mov r9,  [rdi + 8]
    mov r10, [rdi + 16]
    add r8,  [rsp + 0]
    adc r9,  [rsp + 8]
    adc r10, [rsp + 16]         ; r10 <= 6

    mov r11, [rdi + 24]         ; r0
    mov r12, [rdi + 32]         ; r1

    ; Compute (p0, p1, p2, p3) = (r8, r9, r10) * (r11, r12)
    ; d0 = h0 * r0 -> r13 (p0), r14 (p1)
    mov rax, r8
    mul r11
    mov r13, rax
    mov r14, rdx
    xor r15d, r15d              ; p2 = 0
    xor ebx, ebx                ; p3 = 0

    ; d1 = h1 * r0 -> add to (p1, p2, p3)
    mov rax, r9
    mul r11
    add r14, rax
    adc r15, rdx
    adc rbx, 0

    ; d2 = h2 * r0 -> fits in 64 bits (h2<=6, r0<2^60), add to (p2, p3)
    mov rax, r10
    mul r11
    add r15, rax
    adc rbx, rdx

    ; e0 = h0 * r1 -> add to (p1, p2, p3)
    mov rax, r8
    mul r12
    add r14, rax
    adc r15, rdx
    adc rbx, 0

    ; e1 = h1 * r1 -> add to (p2, p3)
    mov rax, r9
    mul r12
    add r15, rax
    adc rbx, rdx

    ; e2 = h2 * r1 -> add to p3
    mov rax, r10
    mul r12
    add rbx, rax

    ; Reduce (p0=r13, p1=r14, p2=r15, p3=rbx) mod 2^130 - 5:
    ; Low 130 bits: h0 = p0, h1 = p1, h2 = p2 & 3
    ; High quotient Q = (p2 >> 2) | (p3 << 62), q1 = p3 >> 2
    mov r8,  r13
    mov r9,  r14
    mov r10, r15
    and r10, 3

    shrd r15, rbx, 2            ; q0
    shr rbx, 2                  ; q1

    ; Add 5 * (q0 + q1 * 2^64) to (r8, r9, r10)
    mov ebp, 5
    mov rax, r15
    mul rbp                     ; rdx:rax = 5 * q0
    add r8,  rax
    adc r9,  rdx
    adc r10, 0

    mov rax, rbx
    mul rbp                     ; rdx:rax = 5 * q1
    add r9,  rax
    adc r10, rdx                ; invariant: r10 <= 4

    mov [rdi + 0],  r8
    mov [rdi + 8],  r9
    mov [rdi + 16], r10

    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; Internal: poly1305_finish(rdi=st40, rsi=key32, rdx=out16)
poly1305_finish:
    mov r8,  [rdi + 0]
    mov r9,  [rdi + 8]
    mov r10, [rdi + 16]

    ; Fold h2 >= 4 into h0..h2
    mov rax, r10
    shr rax, 2
    imul rax, rax, 5
    and r10, 3
    add r8,  rax
    adc r9,  0
    adc r10, 0                  ; now 0 <= h < 2^130

    ; Constant-time subtract p = 2^130 - 5 if h >= p:
    ; g = h + 5; if g2 >= 4 then h = (g0, g1)
    mov rax, r8
    mov rcx, r9
    mov r11, r10
    add rax, 5
    adc rcx, 0
    adc r11, 0
    cmp r11, 4
    cmovae r8, rax
    cmovae r9, rcx

    ; Add s = key[16..31] mod 2^128
    add r8,  [rsi + 16]
    adc r9,  [rsi + 24]
    mov [rdx + 0], r8
    mov [rdx + 8], r9
    ret

; poly1305_mac(rdi=key32, rsi=msg, rdx=msg_len, rcx=out16)
poly1305_mac:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 56                 ; [0..39] st40 + 16B align (32 + 8 + 56 = 96)
    mov r12, rdi                ; key32
    mov r13, rsi                ; msg
    mov r14, rdx                ; msg_len
    mov rbx, rcx                ; out16

    mov rdi, rsp
    mov rsi, r12
    call poly1305_init_state

.loop:
    test r14, r14
    jz .fin
    mov rdx, r14
    cmp rdx, 16
    jbe .do_blk
    mov edx, 16
.do_blk:
    mov rdi, rsp
    mov rsi, r13
    push rdx
    call poly1305_block
    pop rdx
    add r13, rdx
    sub r14, rdx
    jmp .loop

.fin:
    mov rdi, rsp
    mov rsi, r12
    mov rdx, rbx
    call poly1305_finish

    add rsp, 56
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: poly1305_feed_padded16(rdi=st40, rsi=data, rdx=len)
; Feeds data padded with zero bytes to a multiple of 16 bytes into Poly1305.
poly1305_feed_padded16:
    test rdx, rdx
    jz .ret_fast
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; 16-byte pad buffer (3 pushes = 24 + 8 + 16 = 48 = 16*3)
    mov rbx, rdi                ; st40
    mov r12, rsi                ; data
    mov r13, rdx                ; rem
.full16:
    cmp r13, 16
    jb .tail
    mov rdi, rbx
    mov rsi, r12
    mov edx, 16
    call poly1305_block
    add r12, 16
    sub r13, 16
    jmp .full16
.tail:
    test r13, r13
    jz .done
    mov qword [rsp + 0], 0
    mov qword [rsp + 8], 0
    mov rdi, rsp
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 16
    call poly1305_block
.done:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
.ret_fast:
    ret

; Internal: poly1305_aead_mac(rdi=otk32, rsi=aad, rdx=aad_len, rcx=ct, r8=ct_len, r9=out_tag16)
poly1305_aead_mac:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; [0..39] st40, [40..55] lens16, [56] out_tag16 (48+8+72=128)
    mov rbx, rdi                ; otk32
    mov r12, rsi                ; aad
    mov r13, rdx                ; aad_len
    mov r14, rcx                ; ct
    mov r15, r8                 ; ct_len
    mov [rsp + 56], r9          ; out_tag16

    mov rdi, rsp
    mov rsi, rbx
    call poly1305_init_state

    mov rdi, rsp
    mov rsi, r12
    mov rdx, r13
    call poly1305_feed_padded16

    mov rdi, rsp
    mov rsi, r14
    mov rdx, r15
    call poly1305_feed_padded16

    ; 16-byte length trailer: le64(aad_len) || le64(ct_len)
    mov [rsp + 40], r13
    mov [rsp + 48], r15
    mov rdi, rsp
    lea rsi, [rsp + 40]
    mov edx, 16
    call poly1305_block

    mov rdi, rsp
    mov rsi, rbx
    mov rdx, [rsp + 56]
    call poly1305_finish

    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; aead_chacha20_poly1305_encrypt(rdi=key32, rsi=nonce12, rdx=aad, rcx=aad_len,
;                                r8=pt, r9=pt_len, [rsp+8]=ct, [rsp+16]=tag16)
aead_chacha20_poly1305_encrypt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; [0..63] block0 (otk in [0..31]) + 8B align (48+8+72=128)
    mov rbx, rdi                ; key32
    mov r12, rsi                ; nonce12
    mov r13, rdx                ; aad
    mov r14, rcx                ; aad_len
    mov r15, r9                 ; pt_len

    ; 1. Encrypt plaintext with counter=1 (before overwriting r8)
    mov rcx, r8                 ; in = pt
    mov r8,  [rbp + 16]         ; out = ct
    mov r9,  r15                ; len = pt_len
    mov rdi, rbx
    mov esi, 1
    mov rdx, r12
    call chacha20_xor

    ; 2. Generate Poly1305 one-time key with counter=0
    mov rdi, rbx
    xor esi, esi
    mov rdx, r12
    mov rcx, rsp
    call chacha20_block

    ; 3. Compute Poly1305 tag
    mov rdi, rsp                ; otk32
    mov rsi, r13                ; aad
    mov rdx, r14                ; aad_len
    mov rcx, [rbp + 16]         ; ct
    mov r8,  r15                ; ct_len
    mov r9,  [rbp + 24]         ; tag16
    call poly1305_aead_mac

    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; aead_chacha20_poly1305_decrypt(rdi=key32, rsi=nonce12, rdx=aad, rcx=aad_len,
;                                r8=ct, r9=ct_len, [rsp+8]=tag16, [rsp+16]=pt) -> rax (0 ok, -1 bad tag)
aead_chacha20_poly1305_decrypt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88                 ; [0..63] block0, [64..79] expected_tag16, [80] ct_ptr (48+8+88=144)
    mov rbx, rdi                ; key32
    mov r12, rsi                ; nonce12
    mov r13, rdx                ; aad
    mov r14, rcx                ; aad_len
    mov [rsp + 80], r8          ; ct
    mov r15, r9                 ; ct_len

    ; 1. Generate Poly1305 one-time key with counter=0
    mov rdi, rbx
    xor esi, esi
    mov rdx, r12
    mov rcx, rsp
    call chacha20_block

    ; 2. Compute expected Poly1305 tag
    mov rdi, rsp
    mov rsi, r13
    mov rdx, r14
    mov rcx, [rsp + 80]
    mov r8,  r15
    lea r9,  [rsp + 64]
    call poly1305_aead_mac

    ; 3. Constant-time 16-byte tag verification
    mov rdx, [rbp + 16]         ; tag16
    mov rax, [rdx + 0]
    xor rax, [rsp + 64]
    mov rcx, [rdx + 8]
    xor rcx, [rsp + 72]
    or  rax, rcx
    jnz .auth_fail

    ; 4. Decrypt ciphertext with counter=1
    mov rdi, rbx
    mov esi, 1
    mov rdx, r12
    mov rcx, [rsp + 80]         ; in = ct
    mov r8,  [rbp + 24]         ; out = pt
    mov r9,  r15                ; len = ct_len
    call chacha20_xor

    xor eax, eax
    jmp .ret
.auth_fail:
    mov rax, -1
.ret:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


; ============================================================================
; SECTION 5: TLS 1.3 CLIENT (RFC 8446)
; Cipher suite: TLS_CHACHA20_POLY1305_SHA256 (0x1303), Group: X25519 (0x001d)
; ============================================================================

; Internal: tls_is_ipv4_literal(rdi=str, rsi=len) -> eax = 1 if IPv4 literal else 0
tls_is_ipv4_literal:
    test rsi, rsi
    jz .yes
    xor ecx, ecx
.loop:
    movzx eax, byte [rdi + rcx]
    cmp al, '.'
    je .ok
    cmp al, '0'
    jb .no
    cmp al, '9'
    ja .no
.ok:
    inc rcx
    cmp rcx, rsi
    jb .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; Internal: tls_make_nonce(rdi=iv12, rsi=seq_u64, rdx=out_nonce12)
tls_make_nonce:
    mov eax, [rdi + 0]
    mov [rdx + 0], eax
    mov rax, [rdi + 4]
    bswap rsi
    xor rax, rsi
    mov [rdx + 4], rax
    ret

; Internal: tls_derive_traffic_keys(rdi=secret32, rsi=key_out32, rdx=iv_out12)
tls_derive_traffic_keys:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    ; key = HKDF-Expand-Label(secret, "key", "", 32)
    sub rsp, 16
    mov qword [rsp], 32
    mov rdi, rbx
    lea rsi, [rel lbl_key]
    mov edx, 3
    lea rcx, [rel zero32]
    xor r8d, r8d
    mov r9, r12
    call hkdf_expand_label

    ; iv = HKDF-Expand-Label(secret, "iv", "", 12)
    mov qword [rsp], 12
    mov rdi, rbx
    lea rsi, [rel lbl_iv]
    mov edx, 2
    lea rcx, [rel zero32]
    xor r8d, r8d
    mov r9, r13
    call hkdf_expand_label
    add rsp, 16

    pop r13
    pop r12
    pop rbx
    ret

; Internal: tls_send_record(rdi=tls, sil=inner_type, rdx=data, rcx=len) -> rax (0 ok, -1 err)
; Uses io_buf[0..18432] as scratch. Max len = 16384.
tls_send_record:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [0..11] nonce12, [16] ct, [24] tag (48+8+40=96)
    mov rbx, rdi                ; tls
    movzx r12d, sil             ; inner_type
    mov r13, rdx                ; data
    mov r14, rcx                ; len
    mov r15, [rbx + TLS_IO_BUF] ; io_buf

    ; Copy data to io_buf + 5 and append inner_type
    lea rdi, [r15 + 5]
    mov rsi, r13
    mov rdx, r14
    call mem_copy
    mov [r15 + 5 + r14], r12b
    lea r12, [r14 + 1]          ; inner_len = len + 1
    lea rax, [r12 + 16]         ; ct_len = inner_len + 16

    ; Build 5-byte TLS record header (ApplicationData 0x17, TLS 1.2 0x0303)
    mov byte [r15 + 0], 0x17
    mov byte [r15 + 1], 0x03
    mov byte [r15 + 2], 0x03
    mov edx, eax
    shr edx, 8
    mov [r15 + 3], dl
    mov [r15 + 4], al

    ; Compute per-record nonce
    lea rdi, [rbx + TLS_CLIENT_IV]
    mov rsi, [rbx + TLS_CLIENT_SEQ]
    mov rdx, rsp
    call tls_make_nonce

    ; AEAD encrypt in-place
    lea rax, [r15 + 5]          ; ct = io_buf + 5
    lea rdx, [r15 + 5 + r12]    ; tag = io_buf + 5 + inner_len
    sub rsp, 16
    mov [rsp + 0], rax          ; arg7: ct
    mov [rsp + 8], rdx          ; arg8: tag16
    lea rdi, [rbx + TLS_CLIENT_KEY]
    mov rsi, rsp
    add rsi, 16                 ; nonce12
    mov rdx, r15                ; aad = 5-byte header
    mov ecx, 5                  ; aad_len = 5
    mov r8,  rax                ; pt = io_buf + 5
    mov r9,  r12                ; pt_len = inner_len
    call aead_chacha20_poly1305_encrypt
    add rsp, 16

    inc qword [rbx + TLS_CLIENT_SEQ]

    ; Write full record (5 + inner_len + 16 bytes)
    mov edi, [rbx + TLS_FD]
    mov rsi, r15
    lea rdx, [r12 + 21]
    call sys_write_all
    lea rdx, [r12 + 21]
    cmp rax, rdx
    jne .err
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: tls_recv_record(rdi=tls, rsi=out_inner_type_ptr, rdx=out_data_ptr_ptr, rcx=out_len_ptr)
; -> rax = 1 if decrypted record returned, 0 on EOF/CloseNotify, -1 on error.
; Automatically skips ChangeCipherSpec (0x14).
tls_recv_record:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [0..11] nonce12 (48+8+40=96)
    mov rbx, rdi                ; tls
    mov r12, rsi                ; out_inner_type_ptr
    mov r13, rdx                ; out_data_ptr_ptr
    mov r14, rcx                ; out_len_ptr
    mov r15, [rbx + TLS_IO_BUF] ; io_buf

.read_next:
    ; Read 5-byte TLS record header
    mov edi, [rbx + TLS_FD]
    mov rsi, r15
    mov edx, 5
    call sys_read_full
    test rax, rax
    jz .eof
    cmp rax, 5
    jne .err

    movzx eax, byte [r15 + 3]
    shl eax, 8
    movzx ecx, byte [r15 + 4]
    or  eax, ecx                ; eax = rec_len
    cmp eax, 18432
    ja .err
    mov ebp, eax                ; ebp = rec_len

    ; Read record body
    test ebp, ebp
    jz .check_type
    mov edi, [rbx + TLS_FD]
    lea rsi, [r15 + 5]
    mov edx, ebp
    call sys_read_full
    cmp rax, rbp
    jne .err

.check_type:
    movzx eax, byte [r15 + 0]
    cmp al, 0x14                ; ChangeCipherSpec -> ignore
    je .read_next
    cmp al, 0x15                ; Unencrypted Alert
    je .unenc_alert
    cmp al, 0x17                ; Encrypted ApplicationData
    jne .err

    ; Must have at least 1 byte content_type + 16 bytes tag
    cmp ebp, 17
    jb .err
    sub ebp, 16                 ; ebp = pt_len (inner plaintext + type + padding)

    ; Compute per-record nonce
    lea rdi, [rbx + TLS_SERVER_IV]
    mov rsi, [rbx + TLS_SERVER_SEQ]
    mov rdx, rsp
    call tls_make_nonce

    ; AEAD decrypt in-place
    lea rax, [r15 + 5 + rbp]    ; tag16
    lea rdx, [r15 + 5]          ; pt = ct = io_buf + 5
    sub rsp, 16
    mov [rsp + 0], rax          ; arg7: tag16
    mov [rsp + 8], rdx          ; arg8: pt
    lea rdi, [rbx + TLS_SERVER_KEY]
    mov rsi, rsp
    add rsi, 16                 ; nonce12
    mov rdx, r15                ; aad = 5-byte header
    mov ecx, 5
    mov r8,  rdx
    add r8,  5                  ; ct = io_buf + 5
    mov r9,  rbp                ; ct_len = pt_len
    call aead_chacha20_poly1305_decrypt
    add rsp, 16
    test rax, rax
    jnz .err

    inc qword [rbx + TLS_SERVER_SEQ]

    ; Strip trailing zero padding bytes to locate inner content_type
.strip_pad:
    test ebp, ebp
    jz .err
    dec ebp
    movzx eax, byte [r15 + 5 + rbp]
    test al, al
    jz .strip_pad

    mov [r12], al
    lea rax, [r15 + 5]
    mov [r13], rax
    mov [r14], rbp
    mov eax, 1
    jmp .ret

.unenc_alert:
    cmp ebp, 2
    jb .err
    cmp byte [r15 + 6], 0       ; close_notify
    jne .err
.eof:
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; tls_connect(rdi=tls_conn_ptr, rsi=fd, rdx=sni_host, rcx=sni_len) -> rax (0 ok, -1 err)
; Performs full RFC 8446 TLS 1.3 handshake.
; ----------------------------------------------------------------------------
tls_connect:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Local frame (48+8 = 56B before sub -> sub 616 makes 672 = 16*42)
    sub rsp, 616
    ; Stack layout:
    ; [rsp + 0..31]    : client_priv[32]
    ; [rsp + 32..63]   : client_pub[32]
    ; [rsp + 64..95]   : server_pub[32]
    ; [rsp + 96..127]  : shared_secret[32]
    ; [rsp + 128..159] : tmp_secret1[32] (early / derived / finished_key / c_app)
    ; [rsp + 160..191] : tmp_secret2[32] (derived / s_app)
    ; [rsp + 192..223] : th_hash[32]     (transcript snapshot)
    ; [rsp + 224..255] : th_before_fin[32]
    ; [rsp + 256..287] : hs_fin_buf[32]  (server Finished verify_data)
    ; [rsp + 288..319] : verify_buf[32]  (expected/client Finished verify_data)
    ; [rsp + 320..355] : client_fin_msg[36]
    ; [rsp + 360..363] : hs_hdr[4]       (streaming handshake header)
    ; [rsp + 364..367] : hs_hdr_have (dword)
    ; [rsp + 368..371] : hs_rem (dword)
    ; [rsp + 372..375] : hs_fin_have (dword)
    ; [rsp + 376..379] : got_server_fin (dword)
    ; [rsp + 384]      : rec_inner_type (byte)
    ; [rsp + 392]      : rec_data_ptr (qword)
    ; [rsp + 400]      : rec_data_len (qword)
    ; [rsp + 408]      : sni_host (qword)
    ; [rsp + 416]      : sni_len (qword)
    ; [rsp + 424]      : fd (dword)
    ; [rsp + 432]      : hs_buf (qword, 32KB temp buffer for EE/Cert/CertVerify)
    ; [rsp + 440]      : start_us (qword)
    ; [rsp + 448]      : conn_insecure (dword)
    ; [rsp + 452]      : ee_len (dword)
    ; [rsp + 456]      : cert_msg_len (dword)
    ; [rsp + 460]      : cv_msg_len (dword)
    ; [rsp + 464]      : got_cert (dword)
    ; [rsp + 468]      : got_cv (dword)
    ; [rsp + 472]      : cert_overflow (dword)
    ; [rsp + 480..511] : th_before_cv[32]

    mov rbx, rdi                ; tls
    mov [rsp + 424], esi        ; fd
    mov [rsp + 408], rdx        ; sni_host
    mov [rsp + 416], rcx        ; sni_len
    mov qword [rsp + 432], 0    ; hs_buf = NULL

    ; Preserve caller's TLS_INSECURE == 1 before zeroing TlsConn
    xor eax, eax
    cmp dword [rbx + TLS_INSECURE], 1
    sete al
    mov [rsp + 448], eax

    ; Record start timestamp
    call sys_now_us
    mov [rsp + 440], rax

    ; 1. Zero TlsConn, store fd + insecure flag, allocate 64 KB io_buf + 32 KB hs_buf
    mov rdi, rbx
    mov esi, TLS_SIZE
    call mem_zero
    mov eax, [rsp + 424]
    mov [rbx + TLS_FD], eax
    mov eax, [rsp + 448]
    mov [rbx + TLS_INSECURE], eax

    mov edi, 65536
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + TLS_IO_BUF], rax
    mov r15, rax                ; r15 = io_buf

    mov edi, 36864
    call mem_alloc_pages
    test rax, rax
    jz .fail_free
    mov [rsp + 432], rax        ; hs_buf (36KB: +32768=mlkem_dk[2400], +35200=mlkem_ek[1184])

    ; 2. Generate ephemeral X25519 & ML-KEM-768 keypairs
    mov rdi, rsp                ; client_priv
    mov esi, 32
    xor edx, edx
    call sys_getrandom
    cmp rax, 32
    jne .fail_free

    lea rdi, [rsp + 32]         ; client_pub
    mov rsi, rsp                ; client_priv
    call x25519_base

    lea rdi, [rsp + 512]        ; mlkem768 seed64 (d || z)
    mov esi, 64
    xor edx, edx
    call sys_getrandom
    cmp rax, 64
    jne .fail_free

    lea rdi, [rsp + 512]
    mov rsi, [rsp + 432]
    add rsi, 35200              ; mlkem768_ek (1184B)
    mov rdx, [rsp + 432]
    add rdx, 32768              ; mlkem768_dk (2400B)
    call mlkem768_keygen

    ; 3. Build ClientHello inside io_buf:
    ;    [0..4] = 5-byte TLS record header (filled once len is known)
    ;    [5..8] = 4-byte Handshake header (0x01, len24)
    ;    [9..]  = ClientHello body
    lea r12, [r15 + 9]          ; write cursor
    mov byte [r12 + 0], 0x03    ; legacy_version = 0x0303
    mov byte [r12 + 1], 0x03
    add r12, 2

    ; 32-byte client_random
    mov rdi, r12
    mov esi, 32
    xor edx, edx
    call sys_getrandom
    cmp rax, 32
    jne .fail_free
    add r12, 32

    ; 32-byte legacy_session_id (middlebox compatibility)
    mov byte [r12], 32
    inc r12
    mov rdi, r12
    mov esi, 32
    xor edx, edx
    call sys_getrandom
    cmp rax, 32
    jne .fail_free
    add r12, 32

    ; cipher_suites: len=2, TLS_CHACHA20_POLY1305_SHA256 (0x1303)
    mov byte [r12 + 0], 0x00
    mov byte [r12 + 1], 0x02
    mov byte [r12 + 2], 0x13
    mov byte [r12 + 3], 0x03
    ; legacy_compression_methods: len=1, null (0x00)
    mov byte [r12 + 4], 0x01
    mov byte [r12 + 5], 0x00
    add r12, 6

    ; Reserve 2 bytes for extensions total length
    mov r13, r12                ; r13 = ptr to ext_len_be16
    add r12, 2

    ; Extension: server_name (0x0000) if non-empty and not IPv4 literal
    mov rdi, [rsp + 408]
    mov rsi, [rsp + 416]
    test rdi, rdi
    jz .skip_sni
    test rsi, rsi
    jz .skip_sni
    cmp rsi, 255
    ja .skip_sni
    call tls_is_ipv4_literal
    test eax, eax
    jnz .skip_sni

    mov rcx, [rsp + 416]        ; sni_len
    mov byte [r12 + 0], 0x00    ; ext type 0x0000
    mov byte [r12 + 1], 0x00
    lea eax, [ecx + 5]          ; ext len = sni_len + 5
    rol ax, 8
    mov [r12 + 2], ax
    lea eax, [ecx + 3]          ; list len = sni_len + 3
    rol ax, 8
    mov [r12 + 4], ax
    mov byte [r12 + 6], 0x00    ; host_name type = 0
    mov eax, ecx                ; host_name len BE16
    rol ax, 8
    mov [r12 + 7], ax
    add r12, 9
    mov rdi, r12
    mov rsi, [rsp + 408]
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    add r12, rcx

.skip_sni:
    ; Extension: key_share (0x0033): X25519MLKEM768 (0x11EC, 1216B) + x25519 (0x001D, 32B)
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
    mov rsi, [rsp + 432]
    add rsi, 35200              ; mlkem768_ek (1184B)
    mov edx, 1184
    call mem_copy
    add r12, 1184
    mov rdi, r12
    lea rsi, [rsp + 32]         ; x25519 client_pub (32B)
    mov edx, 32
    call mem_copy
    add r12, 32
    ; Fallback key_share entry: x25519 (0x001D, 32B)
    mov byte [r12 + 0], 0x00
    mov byte [r12 + 1], 0x1d
    mov byte [r12 + 2], 0x00
    mov byte [r12 + 3], 0x20
    add r12, 4
    mov rdi, r12
    lea rsi, [rsp + 32]         ; x25519 client_pub (32B)
    mov edx, 32
    call mem_copy
    add r12, 32

    ; Static extensions: supported_versions, supported_groups, signature_algorithms
    mov rdi, r12
    lea rsi, [rel ch_ext_static]
    mov edx, CH_EXT_STATIC_LEN
    call mem_copy
    add r12, CH_EXT_STATIC_LEN

    ; Fill extensions length
    mov rax, r12
    sub rax, r13
    sub rax, 2
    rol ax, 8
    mov [r13 + 0], ax

    ; Fill Handshake header at io_buf[5..8]
    mov rax, r12
    sub rax, r15
    sub rax, 9                  ; hs_body_len
    mov byte [r15 + 5], 0x01    ; ClientHello
    mov byte [r15 + 6], 0x00
    mov rdx, rax
    rol dx, 8
    mov [r15 + 7], dx

    ; Fill TLS record header at io_buf[0..4] (0x16, 0x0301, hs_msg_len)
    add rax, 4                  ; r14 = hs_msg_len
    mov r14, rax
    mov byte [r15 + 0], 0x16
    mov byte [r15 + 1], 0x03
    mov byte [r15 + 2], 0x01
    mov rdx, rax
    rol dx, 8
    mov [r15 + 3], dx

    ; 4. Init transcript SHA-256 and hash ClientHello handshake message
    lea rdi, [rbx + TLS_TRANSCRIPT]
    call sha256_init
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [r15 + 5]
    mov rdx, r14
    call sha256_update

    ; Send ClientHello record
    mov edi, [rbx + TLS_FD]
    mov rsi, r15
    lea rdx, [r14 + 5]
    call sys_write_all
    lea rdx, [r14 + 5]
    cmp rax, rdx
    jne .fail_free

    ; 5. Receive ServerHello (accumulate plaintext handshake record(s) into io_buf+32768)
    lea r12, [r15 + 32768]      ; sh_buf
    xor r13d, r13d              ; sh_have = 0
.read_sh:
    mov edi, [rbx + TLS_FD]
    mov rsi, r15
    mov edx, 5
    call sys_read_full
    cmp rax, 5
    jne .fail_free
    cmp byte [r15 + 0], 0x16    ; must be Handshake
    jne .fail_free
    movzx r14d, byte [r15 + 3]
    shl r14d, 8
    movzx eax, byte [r15 + 4]
    or  r14d, eax               ; rec_len
    test r14d, r14d
    jz .fail_free
    lea rax, [r13 + r14]
    cmp rax, 16384
    ja .fail_free
    mov edi, [rbx + TLS_FD]
    lea rsi, [r12 + r13]
    mov rdx, r14
    call sys_read_full
    cmp rax, r14
    jne .fail_free
    add r13, r14

    cmp r13, 4
    jb .read_sh
    cmp byte [r12 + 0], 0x02    ; ServerHello
    jne .fail_free
    movzx eax, byte [r12 + 1]
    shl eax, 16
    movzx ecx, byte [r12 + 2]
    shl ecx, 8
    or  eax, ecx
    movzx ecx, byte [r12 + 3]
    or  eax, ecx                ; sh_body_len
    lea r14, [rax + 4]          ; sh_total_len
    cmp r13, r14
    jb .read_sh

    ; Hash ServerHello into transcript
    lea rdi, [rbx + TLS_TRANSCRIPT]
    mov rsi, r12
    mov rdx, r14
    call sha256_update

    ; Parse ServerHello:
    ; [0..3] hs_hdr, [4..5] legacy_version, [6..37] random, [38] sid_len
    cmp r14, 44
    jb .fail_free
    ; Check NOT HelloRetryRequest
    xor ecx, ecx
    xor eax, eax
    lea rdx, [rel hrr_random]
.chk_hrr:
    mov r8b, [r12 + 6 + rcx]
    xor r8b, [rdx + rcx]
    or  al, r8b
    inc ecx
    cmp ecx, 32
    jb .chk_hrr
    test al, al
    jz .fail_free               ; HelloRetryRequest unsupported

    ; Skip legacy_session_id_echo
    movzx eax, byte [r12 + 38]
    lea rcx, [rax + 39]         ; offset of cipher_suite
    lea rdx, [rcx + 5]          ; cipher(2) + comp(1) + ext_len(2)
    cmp rdx, r14
    ja .fail_free

    ; Verify cipher_suite == 0x1303 and compression == 0x00
    cmp byte [r12 + rcx + 0], 0x13
    jne .fail_free
    cmp byte [r12 + rcx + 1], 0x03
    jne .fail_free
    cmp byte [r12 + rcx + 2], 0x00
    jne .fail_free

    ; Extensions length
    movzx eax, byte [r12 + rcx + 3]
    shl eax, 8
    movzx edx, byte [r12 + rcx + 4]
    or  eax, edx                ; ext_len
    add rcx, 5                  ; start of extensions
    lea r8, [rcx + rax]         ; ext_end
    cmp r8, r14
    ja .fail_free

    xor r9d, r9d                ; flags: bit0=found_key_share, bit1=found_tls13
.sh_ext_loop:
    lea rax, [rcx + 4]
    cmp rax, r8
    ja .sh_ext_done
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
    ja .fail_free

    cmp edx, 0x0033             ; key_share
    jne .chk_sv
    cmp r10d, 1124
    je .sh_ks_pq
    cmp r10d, 36
    jne .fail_free
    cmp byte [r12 + rcx + 0], 0x00
    jne .fail_free
    cmp byte [r12 + rcx + 1], 0x1d ; x25519
    jne .fail_free
    cmp byte [r12 + rcx + 2], 0x00
    jne .fail_free
    cmp byte [r12 + rcx + 3], 0x20 ; 32 bytes
    jne .fail_free
    ; Copy server_pub[32]
    push rcx
    push r8
    push r9
    push r10
    lea rdi, [rsp + 32 + 64]    ; server_pub
    lea rsi, [r12 + rcx + 4]
    mov edx, 32
    call mem_copy
    pop r10
    pop r9
    pop r8
    pop rcx
    mov dword [rbx + TLS_USED_PQ], 0
    mov dword [rsp + 576], 32
    or  r9d, 1
    jmp .sh_ext_next

.sh_ks_pq:
    cmp byte [r12 + rcx + 0], 0x11
    jne .fail_free
    cmp byte [r12 + rcx + 1], 0xec ; X25519MLKEM768
    jne .fail_free
    cmp byte [r12 + rcx + 2], 0x04
    jne .fail_free
    cmp byte [r12 + rcx + 3], 0x60 ; 1120 bytes (1088 ct + 32 x25519)
    jne .fail_free
    lea rax, [r12 + rcx + 4]
    mov [rsp + 584], rax        ; mlkem768_ct_ptr
    push rcx
    push r8
    push r9
    push r10
    lea rdi, [rsp + 32 + 64]    ; server_pub
    lea rsi, [r12 + rcx + 4 + 1088]
    mov edx, 32
    call mem_copy
    pop r10
    pop r9
    pop r8
    pop rcx
    mov dword [rbx + TLS_USED_PQ], 1
    mov dword [rsp + 576], 64
    or  r9d, 1
    jmp .sh_ext_next

.chk_sv:
    cmp edx, 0x002b             ; supported_versions
    jne .sh_ext_next
    cmp r10d, 2
    jne .fail_free
    cmp byte [r12 + rcx + 0], 0x03
    jne .fail_free
    cmp byte [r12 + rcx + 1], 0x04
    jne .fail_free
    or  r9d, 2

.sh_ext_next:
    add rcx, r10
    jmp .sh_ext_loop

.sh_ext_done:
    cmp r9d, 3
    jne .fail_free

    ; 6. Compute shared secret: X25519MLKEM768 (64B) or X25519 (32B) in [rsp + 512]
    cmp dword [rbx + TLS_USED_PQ], 0
    je .ss_x25519_only
    ; Hybrid: ss_mlkem768 (32B) || ss_x25519 (32B)
    mov rdi, [rsp + 432]
    add rdi, 32768              ; mlkem768_dk
    mov rsi, [rsp + 584]        ; mlkem768_ct (1088B)
    lea rdx, [rsp + 512]        ; shared_secret[0..31]
    call mlkem768_decaps

    lea rdi, [rsp + 544]        ; shared_secret[32..63]
    mov rsi, rsp                ; client_priv
    lea rdx, [rsp + 64]         ; server_pub
    call x25519_scalarmult

    ; Reject all-zero X25519 shared secret (RFC 7748 Section 6.1)
    mov rax, [rsp + 544]
    or  rax, [rsp + 552]
    or  rax, [rsp + 560]
    or  rax, [rsp + 568]
    jz .fail_free
    jmp .ss_ready

.ss_x25519_only:
    lea rdi, [rsp + 512]        ; shared_secret[0..31]
    mov rsi, rsp                ; client_priv
    lea rdx, [rsp + 64]         ; server_pub
    call x25519_scalarmult

    mov rax, [rsp + 512]
    or  rax, [rsp + 520]
    or  rax, [rsp + 528]
    or  rax, [rsp + 536]
    jz .fail_free

.ss_ready:
    ; 7. TLS 1.3 Handshake Key Schedule (RFC 8446 Section 7.1)
    ; early_secret = HKDF-Extract(0*32, 0*32) -> tmp_secret1
    lea rdi, [rel zero32]
    mov esi, 32
    lea rdx, [rel zero32]
    mov ecx, 32
    lea r8,  [rsp + 128]
    call hkdf_extract

    ; derived1 = HKDF-Expand-Label(early_secret, "derived", SHA256(""), 32) -> tmp_secret2
    sub rsp, 16
    mov qword [rsp], 32
    lea rdi, [rsp + 16 + 128]
    lea rsi, [rel lbl_derived]
    mov edx, 7
    lea rcx, [rel sha256_empty]
    mov r8d, 32
    lea r9,  [rsp + 16 + 160]
    call hkdf_expand_label
    add rsp, 16

    ; handshake_secret = HKDF-Extract(derived1, shared_secret[32 or 64]) -> TLS_HS_SECRET
    lea rdi, [rsp + 160]
    mov esi, 32
    lea rdx, [rsp + 512]
    mov ecx, [rsp + 576]
    lea r8,  [rbx + TLS_HS_SECRET]
    call hkdf_extract

    ; th1 = SHA256(ClientHello || ServerHello) -> th_hash
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [rsp + 192]
    call sha256_snapshot

    ; c_hs_secret = HKDF-Expand-Label(hs_secret, "c hs traffic", th1, 32)
    sub rsp, 16
    mov qword [rsp], 32
    lea rdi, [rbx + TLS_HS_SECRET]
    lea rsi, [rel lbl_c_hs_traffic]
    mov edx, 12
    lea rcx, [rsp + 16 + 192]
    mov r8d, 32
    lea r9,  [rbx + TLS_C_HS_SECRET]
    call hkdf_expand_label

    ; s_hs_secret = HKDF-Expand-Label(hs_secret, "s hs traffic", th1, 32)
    mov qword [rsp], 32
    lea rdi, [rbx + TLS_HS_SECRET]
    lea rsi, [rel lbl_s_hs_traffic]
    mov edx, 12
    lea rcx, [rsp + 16 + 192]
    mov r8d, 32
    lea r9,  [rbx + TLS_S_HS_SECRET]
    call hkdf_expand_label
    add rsp, 16

    ; Derive handshake keys & IVs
    lea rdi, [rbx + TLS_C_HS_SECRET]
    lea rsi, [rbx + TLS_CLIENT_KEY]
    lea rdx, [rbx + TLS_CLIENT_IV]
    call tls_derive_traffic_keys

    lea rdi, [rbx + TLS_S_HS_SECRET]
    lea rsi, [rbx + TLS_SERVER_KEY]
    lea rdx, [rbx + TLS_SERVER_IV]
    call tls_derive_traffic_keys

    mov qword [rbx + TLS_CLIENT_SEQ], 0
    mov qword [rbx + TLS_SERVER_SEQ], 0
    mov dword [rbx + TLS_STATE], 1

    ; 8. Receive encrypted server handshake records until Server Finished (type 20)
    mov dword [rsp + 364], 0    ; hs_hdr_have = 0
    mov dword [rsp + 368], 0    ; hs_rem = 0
    mov dword [rsp + 372], 0    ; hs_fin_have = 0
    mov dword [rsp + 376], 0    ; got_server_fin = 0
    mov dword [rsp + 452], 0    ; ee_len = 0
    mov dword [rsp + 456], 0    ; cert_msg_len = 0
    mov dword [rsp + 460], 0    ; cv_msg_len = 0
    mov dword [rsp + 464], 0    ; got_cert = 0
    mov dword [rsp + 468], 0    ; got_cv = 0
    mov dword [rsp + 472], 0    ; cert_overflow = 0

.hs_recv_loop:
    cmp dword [rsp + 376], 0
    jne .server_fin_done

    mov rdi, rbx
    lea rsi, [rsp + 384]        ; rec_inner_type
    lea rdx, [rsp + 392]        ; rec_data_ptr
    lea rcx, [rsp + 400]        ; rec_data_len
    call tls_recv_record
    cmp rax, 1
    jne .fail_free

    cmp byte [rsp + 384], 0x16  ; must be Handshake
    jne .fail_free

    mov r12, [rsp + 392]        ; chunk_ptr
    mov r13, [rsp + 400]        ; chunk_len

.hs_parse_chunk:
    test r13, r13
    jz .hs_recv_loop

    ; Phase A: fill 4-byte handshake header
    mov eax, [rsp + 364]        ; hs_hdr_have
    cmp eax, 4
    jae .hs_parse_body
    mov cl, [r12]
    mov [rsp + 360 + rax], cl
    inc r12
    dec r13
    inc eax
    mov [rsp + 364], eax
    cmp eax, 4
    jb .hs_parse_chunk

    ; Completed 4-byte handshake header
    movzx eax, byte [rsp + 361]
    shl eax, 16
    movzx ecx, byte [rsp + 362]
    shl ecx, 8
    or  eax, ecx
    movzx ecx, byte [rsp + 363]
    or  eax, ecx
    mov [rsp + 368], eax        ; hs_rem

    movzx eax, byte [rsp + 360] ; handshake msg_type
    cmp al, 20                  ; Finished?
    je .hs_start_fin
    cmp al, 8                   ; EncryptedExtensions?
    je .hs_start_ee
    cmp al, 11                  ; Certificate?
    je .hs_start_cert
    cmp al, 15                  ; CertificateVerify?
    je .hs_start_cv
    jmp .hs_hash_hdr

.hs_start_ee:
    mov dword [rsp + 452], 0
    jmp .hs_hash_hdr
.hs_start_cert:
    mov dword [rsp + 456], 0
    mov dword [rsp + 472], 0
    jmp .hs_hash_hdr
.hs_start_cv:
    mov dword [rsp + 460], 0
    ; RFC 8446 Section 4.4.3: snapshot transcript hash RIGHT BEFORE CertificateVerify
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [rsp + 480]        ; th_before_cv
    call sha256_snapshot

.hs_hash_hdr:
    ; Non-Finished handshake message: hash 4-byte header into transcript
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [rsp + 360]
    mov edx, 4
    call sha256_update
    jmp .hs_check_msg_end

.hs_start_fin:
    cmp dword [rsp + 368], 32   ; Finished verify_data must be 32 bytes
    jne .fail_free
    mov dword [rsp + 372], 0
    ; Snapshot transcript BEFORE Server Finished
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [rsp + 224]        ; th_before_fin
    call sha256_snapshot
    jmp .hs_check_msg_end

.hs_parse_body:
    mov eax, [rsp + 368]        ; hs_rem
    test eax, eax
    jz .hs_check_msg_end
    mov r14, r13
    cmp r14, rax
    jbe .hs_take_ok
    mov r14, rax                ; take = min(chunk_len, hs_rem)
.hs_take_ok:
    movzx eax, byte [rsp + 360]
    cmp al, 20
    je .hs_body_fin

    ; Stream non-Finished bytes into transcript SHA-256
    lea rdi, [rbx + TLS_TRANSCRIPT]
    mov rsi, r12
    mov rdx, r14
    call sha256_update

    ; Also capture body for EncryptedExtensions(8), Certificate(11), CertificateVerify(15)
    movzx eax, byte [rsp + 360]
    cmp al, 8
    je .cap_ee
    cmp al, 11
    je .cap_cert
    cmp al, 15
    je .cap_cv
    jmp .hs_body_adv

.cap_ee:
    mov eax, [rsp + 452]
    lea rcx, [rax + r14]
    cmp rcx, 4096
    ja .hs_body_adv
    mov rdi, [rsp + 432]        ; hs_buf + 0
    add rdi, rax
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    add [rsp + 452], r14d
    jmp .hs_body_adv

.cap_cert:
    mov eax, [rsp + 456]
    lea rcx, [rax + r14]
    cmp rcx, 24576
    ja .cap_cert_ovf
    mov rdi, [rsp + 432]
    add rdi, 4096               ; hs_buf + 4096
    add rdi, rax
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    add [rsp + 456], r14d
    jmp .hs_body_adv
.cap_cert_ovf:
    mov dword [rsp + 472], 1
    jmp .hs_body_adv

.cap_cv:
    mov eax, [rsp + 460]
    lea rcx, [rax + r14]
    cmp rcx, 2048
    ja .hs_body_adv
    mov rdi, [rsp + 432]
    add rdi, 28672              ; hs_buf + 28672
    add rdi, rax
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    add [rsp + 460], r14d
    jmp .hs_body_adv

.hs_body_fin:
    mov eax, [rsp + 372]
    lea rdi, [rsp + 256 + rax]  ; hs_fin_buf + hs_fin_have
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    add [rsp + 372], r14d

.hs_body_adv:
    add r12, r14
    sub r13, r14
    sub [rsp + 368], r14d

.hs_check_msg_end:
    cmp dword [rsp + 368], 0
    jne .hs_parse_chunk
    mov dword [rsp + 364], 0    ; reset for next handshake msg
    movzx eax, byte [rsp + 360]
    cmp al, 8
    je .finish_ee
    cmp al, 11
    je .finish_cert
    cmp al, 15
    je .finish_cv
    cmp al, 20
    jne .hs_parse_chunk
    jmp .finish_server_fin

.finish_ee:
    ; Parse EncryptedExtensions for ALPN (0x0010)
    mov r8, [rsp + 432]         ; ee_buf
    mov r9d, [rsp + 452]        ; ee_len
    cmp r9d, 2
    jb .hs_parse_chunk
    movzx eax, byte [r8 + 0]
    shl eax, 8
    movzx ecx, byte [r8 + 1]
    or  eax, ecx                ; ext_total_len
    lea r10d, [eax + 2]
    cmp r10d, r9d
    ja .hs_parse_chunk
    mov ecx, 2                  ; pos
.ee_ext_loop:
    lea eax, [ecx + 4]
    cmp eax, r10d
    ja .hs_parse_chunk
    movzx edx, byte [r8 + rcx + 0]
    shl edx, 8
    movzx eax, byte [r8 + rcx + 1]
    or  edx, eax                ; etype
    movzx r11d, byte [r8 + rcx + 2]
    shl r11d, 8
    movzx eax, byte [r8 + rcx + 3]
    or  r11d, eax               ; elen
    add ecx, 4
    lea eax, [ecx + r11d]
    cmp eax, r10d
    ja .hs_parse_chunk
    cmp edx, 0x0010             ; ALPN?
    jne .ee_ext_next
    ; ALPN: uint16 list_len, uint8 proto_len, proto[]
    cmp r11d, 5
    jb .ee_ext_next
    cmp byte [r8 + rcx + 2], 2
    jne .ee_ext_next
    cmp word [r8 + rcx + 3], "h2"
    jne .ee_ext_next
    mov dword [rbx + TLS_ALPN_PROTO], 1
.ee_ext_next:
    add ecx, r11d
    jmp .ee_ext_loop

.finish_cert:
    mov dword [rsp + 464], 1
    jmp .hs_parse_chunk

.finish_cv:
    mov dword [rsp + 468], 1
    jmp .hs_parse_chunk

.finish_server_fin:
    ; Verify Server Finished MAC!
    ; finished_key = HKDF-Expand-Label(s_hs_secret, "finished", "", 32) -> tmp_secret1
    sub rsp, 16
    mov qword [rsp], 32
    lea rdi, [rbx + TLS_S_HS_SECRET]
    lea rsi, [rel lbl_finished]
    mov edx, 8
    lea rcx, [rel zero32]
    xor r8d, r8d
    lea r9,  [rsp + 16 + 128]
    call hkdf_expand_label
    add rsp, 16

    ; expected = HMAC-SHA256(finished_key, th_before_fin) -> verify_buf
    lea rdi, [rsp + 128]
    mov esi, 32
    lea rdx, [rsp + 224]
    mov ecx, 32
    lea r8,  [rsp + 288]
    call hmac_sha256

    ; Constant-time 32-byte compare hs_fin_buf vs verify_buf
    mov rax, [rsp + 256]
    xor rax, [rsp + 288]
    mov rcx, [rsp + 264]
    xor rcx, [rsp + 296]
    or  rax, rcx
    mov rcx, [rsp + 272]
    xor rcx, [rsp + 304]
    or  rax, rcx
    mov rcx, [rsp + 280]
    xor rcx, [rsp + 312]
    or  rax, rcx
    jnz .fail_free

    ; Hash Server Finished (header + 32B body) into transcript
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [rsp + 360]
    mov edx, 4
    call sha256_update
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [rsp + 256]
    mov edx, 32
    call sha256_update

    mov dword [rsp + 376], 1
    jmp .server_fin_done

.server_fin_done:
    ; 8b. FAIL-CLOSED X.509 Certificate Chain & TLS CertificateVerify Verification
    cmp dword [rel g_tls_insecure], 0
    jne .skip_x509
    cmp dword [rbx + TLS_INSECURE], 0
    jne .skip_x509

    ; Must have received Certificate, CertificateVerify, without overflow
    cmp dword [rsp + 464], 1
    jne .fail_free
    cmp dword [rsp + 468], 1
    jne .fail_free
    cmp dword [rsp + 472], 0
    jne .fail_free

    ; Parse TLS 1.3 Certificate message body at hs_buf + 4096
    mov r12, [rsp + 432]
    lea r13, [r12 + 4096]       ; cert_body
    mov r14d, [rsp + 456]       ; cert_msg_len
    cmp r14d, 4
    jb .fail_free
    movzx eax, byte [r13]       ; certificate_request_context_len
    lea ecx, [eax + 1]          ; pos
    lea eax, [ecx + 3]
    cmp eax, r14d
    ja .fail_free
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
    ja .fail_free

    lea r9,  [r12 + 30720]      ; cert_ptrs[8]
    lea r10, [r12 + 30784]      ; cert_lens[8]
    xor r11d, r11d              ; cert_count = 0
.parse_certs_loop:
    cmp ecx, r8d
    jae .parse_certs_done
    cmp r11d, 8
    jae .parse_certs_done
    lea eax, [ecx + 3]
    cmp eax, r8d
    ja .fail_free
    movzx edx, byte [r13 + rcx + 0]
    shl edx, 16
    movzx eax, byte [r13 + rcx + 1]
    shl eax, 8
    or  edx, eax
    movzx eax, byte [r13 + rcx + 2]
    or  edx, eax                ; cert_len
    add ecx, 3
    test edx, edx
    jz .fail_free
    lea eax, [ecx + edx + 2]
    cmp eax, r8d
    ja .fail_free
    lea rax, [r13 + rcx]
    mov [r9 + r11*8], rax       ; cert_ptrs[cert_count]
    mov [r10 + r11*4], edx      ; cert_lens[cert_count]
    inc r11d
    add ecx, edx
    ; Skip per-cert extensions (uint16 len)
    movzx edx, byte [r13 + rcx + 0]
    shl edx, 8
    movzx eax, byte [r13 + rcx + 1]
    or  edx, eax
    add ecx, 2
    lea eax, [ecx + edx]
    cmp eax, r8d
    ja .fail_free
    add ecx, edx
    jmp .parse_certs_loop

.parse_certs_done:
    test r11d, r11d
    jz .fail_free

    ; Verify X.509 certificate chain against system trust store & hostname
    mov rdi, r9                 ; cert_ptrs
    mov rsi, r10                ; cert_lens_u32
    mov rdx, r11                ; cert_count
    mov rcx, [rsp + 408]        ; sni_host
    mov r8,  [rsp + 416]        ; sni_len
    call x509_verify_chain
    test rax, rax
    jnz .fail_free

    ; Parse TLS 1.3 CertificateVerify body at hs_buf + 28672
    mov r12, [rsp + 432]
    lea r13, [r12 + 28672]      ; cv_body
    mov r14d, [rsp + 460]       ; cv_msg_len
    cmp r14d, 4
    jb .fail_free
    movzx edx, byte [r13 + 0]
    shl edx, 8
    movzx eax, byte [r13 + 1]
    or  edx, eax                ; sig_alg_u16
    movzx r8d, byte [r13 + 2]
    shl r8d, 8
    movzx eax, byte [r13 + 3]
    or  r8d, eax                ; sig_len
    lea eax, [r8d + 4]
    cmp eax, r14d
    jne .fail_free

    ; Verify CertificateVerify signature over RFC 8446 Section 4.4.3 transcript
    mov rdi, [r12 + 30720]      ; cert_ptrs[0] (leaf_der)
    mov esi, [r12 + 30784]      ; cert_lens[0] (leaf_len)
    ; rdx = sig_alg_u16, r8 = sig_len
    lea rcx, [r13 + 4]          ; sig_ptr
    lea r9,  [rsp + 480]        ; th_before_cv[32]
    call x509_verify_tls_cert_verify
    test rax, rax
    jnz .fail_free

    mov dword [rbx + TLS_CERT_VERIFIED], 1
    jmp .x509_done

.skip_x509:
    mov dword [rbx + TLS_CERT_VERIFIED], 0
.x509_done:
    ; 9. Derive Application Traffic Secrets & Master Secret
    ; th2 = SHA256(transcript through Server Finished) -> th_hash
    lea rdi, [rbx + TLS_TRANSCRIPT]
    lea rsi, [rsp + 192]
    call sha256_snapshot

    ; derived2 = HKDF-Expand-Label(hs_secret, "derived", SHA256(""), 32) -> tmp_secret1
    sub rsp, 16
    mov qword [rsp], 32
    lea rdi, [rbx + TLS_HS_SECRET]
    lea rsi, [rel lbl_derived]
    mov edx, 7
    lea rcx, [rel sha256_empty]
    mov r8d, 32
    lea r9,  [rsp + 16 + 128]
    call hkdf_expand_label
    add rsp, 16

    ; master_secret = HKDF-Extract(derived2, 0*32) -> TLS_MASTER_SECRET
    lea rdi, [rsp + 128]
    mov esi, 32
    lea rdx, [rel zero32]
    mov ecx, 32
    lea r8,  [rbx + TLS_MASTER_SECRET]
    call hkdf_extract

    ; c_app_secret -> tmp_secret1, s_app_secret -> tmp_secret2
    sub rsp, 16
    mov qword [rsp], 32
    lea rdi, [rbx + TLS_MASTER_SECRET]
    lea rsi, [rel lbl_c_ap_traffic]
    mov edx, 12
    lea rcx, [rsp + 16 + 192]
    mov r8d, 32
    lea r9,  [rsp + 16 + 128]
    call hkdf_expand_label

    mov qword [rsp], 32
    lea rdi, [rbx + TLS_MASTER_SECRET]
    lea rsi, [rel lbl_s_ap_traffic]
    mov edx, 12
    lea rcx, [rsp + 16 + 192]
    mov r8d, 32
    lea r9,  [rsp + 16 + 160]
    call hkdf_expand_label
    add rsp, 16

    ; 10. Send Client ChangeCipherSpec (middlebox compat)
    mov edi, [rbx + TLS_FD]
    lea rsi, [rel tls_ccs_record]
    mov edx, 6
    call sys_write_all
    cmp rax, 6
    jne .fail_free

    ; 11. Compute and send encrypted Client Finished (using client handshake keys)
    ; client_finished_key = HKDF-Expand-Label(c_hs_secret, "finished", "", 32) -> verify_buf
    sub rsp, 16
    mov qword [rsp], 32
    lea rdi, [rbx + TLS_C_HS_SECRET]
    lea rsi, [rel lbl_finished]
    mov edx, 8
    lea rcx, [rel zero32]
    xor r8d, r8d
    lea r9,  [rsp + 16 + 288]
    call hkdf_expand_label
    add rsp, 16

    ; client_fin_msg = {0x14, 0x00, 0x00, 0x20} || HMAC-SHA256(client_finished_key, th2)
    mov byte [rsp + 320], 0x14
    mov byte [rsp + 321], 0x00
    mov byte [rsp + 322], 0x00
    mov byte [rsp + 323], 0x20
    lea rdi, [rsp + 288]
    mov esi, 32
    lea rdx, [rsp + 192]        ; th2
    mov ecx, 32
    lea r8,  [rsp + 324]
    call hmac_sha256

    mov rdi, rbx
    mov sil, 0x16               ; Handshake inner content type
    lea rdx, [rsp + 320]
    mov ecx, 36
    call tls_send_record
    test rax, rax
    jnz .fail_free

    ; 12. Switch to Application Traffic Keys & IVs
    lea rdi, [rsp + 128]        ; c_app_secret
    lea rsi, [rbx + TLS_CLIENT_KEY]
    lea rdx, [rbx + TLS_CLIENT_IV]
    call tls_derive_traffic_keys

    lea rdi, [rsp + 160]        ; s_app_secret
    lea rsi, [rbx + TLS_SERVER_KEY]
    lea rdx, [rbx + TLS_SERVER_IV]
    call tls_derive_traffic_keys

    mov qword [rbx + TLS_CLIENT_SEQ], 0
    mov qword [rbx + TLS_SERVER_SEQ], 0
    mov dword [rbx + TLS_PT_OFF], 0
    mov dword [rbx + TLS_PT_LEN], 0
    mov dword [rbx + TLS_STATE], 2

    ; Free temp handshake buffer (after wiping ML-KEM dk) & record total TLS+X.509 handshake time
    mov rdi, [rsp + 432]
    test rdi, rdi
    jz .no_free_hs_ok
    add rdi, 32768
    mov esi, 2400
    call mem_zero
    mov rdi, [rsp + 432]
    mov esi, 36864
    call mem_free_pages
    mov qword [rsp + 432], 0
.no_free_hs_ok:
    call sys_now_us
    sub rax, [rsp + 440]
    mov [rbx + TLS_HS_US], eax

    ; Wipe stack secrets
    mov rdi, rsp
    mov esi, 360
    call mem_zero
    lea rdi, [rsp + 512]
    mov esi, 64
    call mem_zero

    xor eax, eax
    jmp .ret

.fail_free:
    mov rdi, [rsp + 432]
    test rdi, rdi
    jz .no_free_hs_err
    add rdi, 32768
    mov esi, 2400
    call mem_zero
    mov rdi, [rsp + 432]
    mov esi, 36864
    call mem_free_pages
    mov qword [rsp + 432], 0
.no_free_hs_err:
    mov rdi, [rbx + TLS_IO_BUF]
    mov esi, 65536
    call mem_free_pages
    mov qword [rbx + TLS_IO_BUF], 0
.fail:
    mov rdi, rsp
    mov esi, 360
    call mem_zero
    lea rdi, [rsp + 512]
    mov esi, 64
    call mem_zero
    mov rax, -1
.ret:
    add rsp, 616
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; tls_write(rdi=tls_conn_ptr, rsi=buf, rdx=len) -> rax = bytes written or -1
; ----------------------------------------------------------------------------
tls_write:
    cmp dword [rdi + TLS_STATE], 2
    jne .err_fast
    test rdx, rdx
    jz .zero_fast
    push rbx
    push r12
    push r13
    push r14
    push r15                    ; 5 pushes + 8 ret = 48 (16B aligned)
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx                ; remaining
    xor r14, r14                ; total written
.loop:
    test r13, r13
    jz .done
    mov r15, r13
    cmp r15, 16384
    jbe .send
    mov r15d, 16384
.send:
    mov rdi, rbx
    mov sil, 0x17               ; ApplicationData
    mov rdx, r12
    mov rcx, r15
    call tls_send_record
    test rax, rax
    jnz .err
    add r12, r15
    sub r13, r15
    add r14, r15
    jmp .loop
.done:
    mov rax, r14
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.err_fast:
    mov rax, -1
    ret
.zero_fast:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; tls_read(rdi=tls_conn_ptr, rsi=buf, rdx=cap) -> rax (>0 bytes, 0 EOF, -1 err)
; ----------------------------------------------------------------------------
tls_read:
    cmp dword [rdi + TLS_STATE], 2
    jne .err_fast
    test rdx, rdx
    jz .eof_fast
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 40                 ; [0] inner_type, [8] data_ptr, [16] data_len (32+8+40=80)
    mov rbx, rdi                ; tls
    mov r12, rsi                ; buf
    mov r13, rdx                ; cap

    ; 1. Serve buffered plaintext if available
    mov eax, [rbx + TLS_PT_LEN]
    test eax, eax
    jz .read_rec
    mov r14, r13
    cmp r14, rax
    jbe .take_buf
    mov r14, rax
.take_buf:
    mov rdi, r12
    mov rsi, [rbx + TLS_IO_BUF]
    add rsi, 32768
    mov ecx, [rbx + TLS_PT_OFF]
    add rsi, rcx
    mov rdx, r14
    call mem_copy
    add [rbx + TLS_PT_OFF], r14d
    sub [rbx + TLS_PT_LEN], r14d
    mov rax, r14
    jmp .ret

.read_rec:
    mov rdi, rbx
    lea rsi, [rsp + 0]          ; inner_type
    lea rdx, [rsp + 8]          ; data_ptr
    lea rcx, [rsp + 16]         ; data_len
    call tls_recv_record
    test rax, rax
    js .err
    jz .eof

    movzx eax, byte [rsp + 0]
    cmp al, 0x16                ; Post-handshake Handshake (NewSessionTicket, etc.) -> ignore
    je .read_rec
    cmp al, 0x15                ; Encrypted Alert
    je .handle_alert
    cmp al, 0x17                ; ApplicationData
    jne .err

    mov r14, [rsp + 16]         ; data_len
    test r14, r14
    jz .read_rec                ; ignore empty AppData record

    cmp r14, r13
    jbe .copy_all

    ; Copy cap bytes to caller, buffer remainder at io_buf + 32768
    mov rdi, r12
    mov rsi, [rsp + 8]
    mov rdx, r13
    call mem_copy

    sub r14, r13                ; rem
    mov rdi, [rbx + TLS_IO_BUF]
    add rdi, 32768
    mov rsi, [rsp + 8]
    add rsi, r13
    mov rdx, r14
    call mem_copy
    mov dword [rbx + TLS_PT_OFF], 0
    mov [rbx + TLS_PT_LEN], r14d
    mov rax, r13
    jmp .ret

.copy_all:
    mov rdi, r12
    mov rsi, [rsp + 8]
    mov rdx, r14
    call mem_copy
    mov rax, r14
    jmp .ret

.handle_alert:
    cmp qword [rsp + 16], 2
    jb .err
    mov rax, [rsp + 8]
    cmp byte [rax + 1], 0       ; close_notify
    jne .err
.eof:
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 40
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.eof_fast:
    xor eax, eax
    ret
.err_fast:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; tls_close(rdi=tls_conn_ptr) - sends CloseNotify, frees io_buf, zeroes keys
; ----------------------------------------------------------------------------
tls_close:
    test rdi, rdi
    jz .ret_fast
    push rbx
    mov rbx, rdi

    cmp dword [rbx + TLS_STATE], 2
    jne .free_buf
    cmp qword [rbx + TLS_IO_BUF], 0
    je .free_buf
    ; Send encrypted CloseNotify alert (best-effort)
    mov rdi, rbx
    mov sil, 0x15
    lea rdx, [rel tls_close_alert]
    mov ecx, 2
    call tls_send_record

.free_buf:
    mov rdi, [rbx + TLS_IO_BUF]
    test rdi, rdi
    jz .wipe
    mov esi, 65536
    call mem_free_pages

.wipe:
    mov rdi, rbx
    mov esi, TLS_SIZE
    call mem_zero
    mov dword [rbx + TLS_STATE], 3
    pop rbx
.ret_fast:
    ret

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
