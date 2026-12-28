; src/net/mlkem768.asm - Pure x86-64 Assembly Keccak-f[1600] (FIPS 202) & ML-KEM-768 (FIPS 203)
; Implements:
;   - Keccak-f[1600] (24 rounds)
;   - SHA3-256, SHA3-512, SHAKE128, SHAKE256
;   - Exact NIST FIPS 203 ML-KEM-768 (k=3, n=256, q=3329, eta1=2, eta2=2, du=10, dv=4)
;     * KeyGen (ek=1184B, dk=2400B, G(d || 0x03) domain separation)
;     * Encaps (ct=1088B, ss=32B)
;     * Decaps (constant-time ciphertext verification + implicit rejection J(z || ct))
; Zero libc, zero external libraries. System V AMD64 ABI.

%include "syscall.inc"
%include "abi.inc"

extern mem_copy, mem_zero

%define MLKEM_Q         3329
%define MLKEM_K         3
%define MLKEM_N         256
%define MLKEM_POLY_SZ   512     ; 256 * uint16
%define MLKEM_VEC_SZ    1536    ; 3 * 512
%define MLKEM_MOD_MAGIC 20642678 ; floor(2^36 / 3329)

; Constant-time canonical reduction: eax = eax mod 3329 in [0, 3328]
; Requires unsigned eax < 44,329,064 (zero-extended in rax). Clobbers rdx.
%macro MOD_Q_EAX 0
    mov edx, eax
    imul rax, rax, MLKEM_MOD_MAGIC
    shr rax, 36
    imul eax, eax, MLKEM_Q
    sub edx, eax
    lea eax, [edx - MLKEM_Q]
    test eax, eax
    cmovs eax, edx
%endmacro

section .rodata

; Keccak-f[1600] 24 round constants
align 8
keccak_rc:
    dq 0x0000000000000001, 0x0000000000008082, 0x800000000000808a, 0x8000000080008000
    dq 0x000000000000808b, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009
    dq 0x000000000000008a, 0x0000000000000088, 0x0000000080008009, 0x000000008000000a
    dq 0x000000008000808b, 0x800000000000008b, 0x8000000000008089, 0x8000000000008003
    dq 0x8000000000008002, 0x8000000000000080, 0x000000000000800a, 0x800000008000000a
    dq 0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008

keccak_pi_lane:
    db 10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4
    db 15, 23, 19, 13, 12, 2, 20, 14, 22, 9, 6, 1

keccak_rho_rot:
    db 1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14
    db 27, 41, 56, 8, 25, 43, 62, 18, 39, 61, 20, 44

; FIPS 203 NTT zetas: 17^BitRev7(i) mod 3329 for i = 0..127
align 2
mlkem_zetas:
    dw    1, 1729, 2580, 3289, 2642,  630, 1897,  848
    dw 1062, 1919,  193,  797, 2786, 3260,  569, 1746
    dw  296, 2447, 1339, 1476, 3046,   56, 2240, 1333
    dw 1426, 2094,  535, 2882, 2393, 2879, 1974,  821
    dw  289,  331, 3253, 1756, 1197, 2304, 2277, 2055
    dw  650, 1977, 2513,  632, 2865,   33, 1320, 1915
    dw 2319, 1435,  807,  452, 1438, 2868, 1534, 2402
    dw 2647, 2617, 1481,  648, 2474, 3110, 1227,  910
    dw   17, 2761,  583, 2649, 1637,  723, 2288, 1100
    dw 1409, 2662, 3281,  233,  756, 2156, 3015, 3050
    dw 1703, 1651, 2789, 1789, 1847,  952, 1461, 2687
    dw  939, 2308, 2437, 2388,  733, 2337,  268,  641
    dw 1584, 2298, 2037, 3220,  375, 2549, 2090, 1645
    dw 1063,  319, 2773,  757, 2099,  561, 2466, 2594
    dw 2804, 1092,  403, 1026, 1143, 2150, 2775,  886
    dw 1722, 1212, 1874, 1029, 2110, 2935,  885, 2154

; FIPS 203 BaseCaseMultiply gammas: 17^(2*BitRev7(i) + 1) mod 3329 for i = 0..127
align 2
mlkem_gammas:
    dw   17, 3312, 2761,  568,  583, 2746, 2649,  680
    dw 1637, 1692,  723, 2606, 2288, 1041, 1100, 2229
    dw 1409, 1920, 2662,  667, 3281,   48,  233, 3096
    dw  756, 2573, 2156, 1173, 3015,  314, 3050,  279
    dw 1703, 1626, 1651, 1678, 2789,  540, 1789, 1540
    dw 1847, 1482,  952, 2377, 1461, 1868, 2687,  642
    dw  939, 2390, 2308, 1021, 2437,  892, 2388,  941
    dw  733, 2596, 2337,  992,  268, 3061,  641, 2688
    dw 1584, 1745, 2298, 1031, 2037, 1292, 3220,  109
    dw  375, 2954, 2549,  780, 2090, 1239, 1645, 1684
    dw 1063, 2266,  319, 3010, 2773,  556,  757, 2572
    dw 2099, 1230,  561, 2768, 2466,  863, 2594,  735
    dw 2804,  525, 1092, 2237,  403, 2926, 1026, 2303
    dw 1143, 2186, 2150, 1179, 2775,  554,  886, 2443
    dw 1722, 1607, 1212, 2117, 1874, 1455, 1029, 2300
    dw 2110, 1219, 2935,  394,  885, 2444, 2154, 1175

section .text

global keccak_f1600, sha3_256, sha3_512, shake128, shake256
global mlkem768_keygen, mlkem768_encaps, mlkem768_decaps


; ============================================================================
; SECTION 1: Keccak-f[1600] & FIPS 202 Sponge (SHA3-256/512, SHAKE128/256)
; ============================================================================

; keccak_f1600(rdi=state200)
keccak_f1600:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56                 ; [0..39] D[5], 16B aligned (48+8+56=112)

    lea rbp, [rel keccak_rc]
    lea r13, [rel keccak_pi_lane]
    lea r14, [rel keccak_rho_rot]
    xor r15d, r15d              ; round = 0..23

.round_lp:
    ; --- Step 1: Theta ---
    ; C[0..4] in r8..r12
    mov r8,  [rdi + 0]
    xor r8,  [rdi + 40]
    xor r8,  [rdi + 80]
    xor r8,  [rdi + 120]
    xor r8,  [rdi + 160]

    mov r9,  [rdi + 8]
    xor r9,  [rdi + 48]
    xor r9,  [rdi + 88]
    xor r9,  [rdi + 128]
    xor r9,  [rdi + 168]

    mov r10, [rdi + 16]
    xor r10, [rdi + 56]
    xor r10, [rdi + 96]
    xor r10, [rdi + 136]
    xor r10, [rdi + 176]

    mov r11, [rdi + 24]
    xor r11, [rdi + 64]
    xor r11, [rdi + 104]
    xor r11, [rdi + 144]
    xor r11, [rdi + 184]

    mov r12, [rdi + 32]
    xor r12, [rdi + 72]
    xor r12, [rdi + 112]
    xor r12, [rdi + 152]
    xor r12, [rdi + 192]

    ; D[x] = C[(x+4)%5] ^ rol64(C[(x+1)%5], 1)
    mov rax, r9
    rol rax, 1
    xor rax, r12
    mov [rsp + 0], rax

    mov rax, r10
    rol rax, 1
    xor rax, r8
    mov [rsp + 8], rax

    mov rax, r11
    rol rax, 1
    xor rax, r9
    mov [rsp + 16], rax

    mov rax, r12
    rol rax, 1
    xor rax, r10
    mov [rsp + 24], rax

    mov rax, r8
    rol rax, 1
    xor rax, r11
    mov [rsp + 32], rax

    ; Apply D[0..4] across all 5 rows
    mov r8,  [rsp + 0]
    mov r9,  [rsp + 8]
    mov r10, [rsp + 16]
    mov r11, [rsp + 24]
    mov r12, [rsp + 32]
    xor ecx, ecx
.theta_apply:
    xor [rdi + rcx + 0],  r8
    xor [rdi + rcx + 8],  r9
    xor [rdi + rcx + 16], r10
    xor [rdi + rcx + 24], r11
    xor [rdi + rcx + 32], r12
    add ecx, 40
    cmp ecx, 200
    jb .theta_apply

    ; --- Step 2: Rho & Pi (24-step cycle starting at lane 1) ---
    mov rax, [rdi + 8]          ; current = A[1]
    xor r8d, r8d                ; t = 0..23
.rhopi_lp:
    movzx edx, byte [r13 + r8]  ; dest lane j
    mov rbx, [rdi + rdx*8]      ; tmp = A[j]
    mov cl, [r14 + r8]          ; rotation
    rol rax, cl
    mov [rdi + rdx*8], rax      ; A[j] = rol(current, r)
    mov rax, rbx                ; current = tmp
    inc r8d
    cmp r8d, 24
    jb .rhopi_lp

    ; --- Step 3: Chi ---
    xor ecx, ecx
.chi_lp:
    mov r8,  [rdi + rcx + 0]
    mov r9,  [rdi + rcx + 8]
    mov r10, [rdi + rcx + 16]
    mov r11, [rdi + rcx + 24]
    mov r12, [rdi + rcx + 32]

    mov rax, r9
    not rax
    and rax, r10
    xor rax, r8
    mov [rdi + rcx + 0], rax

    mov rax, r10
    not rax
    and rax, r11
    xor rax, r9
    mov [rdi + rcx + 8], rax

    mov rax, r11
    not rax
    and rax, r12
    xor rax, r10
    mov [rdi + rcx + 16], rax

    mov rax, r12
    not rax
    and rax, r8
    xor rax, r11
    mov [rdi + rcx + 24], rax

    mov rax, r8
    not rax
    and rax, r9
    xor rax, r12
    mov [rdi + rcx + 32], rax

    add ecx, 40
    cmp ecx, 200
    jb .chi_lp

    ; --- Step 4: Iota ---
    mov rax, [rbp + r15*8]
    xor [rdi], rax

    inc r15d
    cmp r15d, 24
    jb .round_lp

    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; Internal: keccak_absorb(rdi=state200, esi=pos, edx=rate, rcx=data, r8=len) -> eax=new_pos
keccak_absorb:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; state
    mov r12d, esi               ; pos
    mov r13d, edx               ; rate
    mov r14, rcx                ; data
    mov r15, r8                 ; len

.lp:
    test r15, r15
    jz .done
    mov al, [r14]
    xor [rbx + r12], al
    inc r14
    inc r12d
    dec r15
    cmp r12d, r13d
    jb .lp
    mov rdi, rbx
    call keccak_f1600
    xor r12d, r12d
    jmp .lp

.done:
    mov eax, r12d
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: keccak_finalize_squeeze(rdi=state200, esi=pos, edx=rate, cl=dom, r8=out, r9=out_len)
keccak_finalize_squeeze:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; state
    mov r12d, edx               ; rate
    mov r13, r8                 ; out
    mov r14, r9                 ; out_len

    xor [rbx + rsi], cl         ; domain separator
    lea eax, [r12d - 1]
    xor byte [rbx + rax], 0x80  ; pad10*1 final bit

    mov rdi, rbx
    call keccak_f1600

.sq_lp:
    test r14, r14
    jz .done
    mov r15, r14
    cmp r15, r12
    jbe .cp
    mov r15, r12
.cp:
    mov rdi, r13
    mov rsi, rbx
    mov rdx, r15
    call mem_copy
    add r13, r15
    sub r14, r15
    jz .done
    mov rdi, rbx
    call keccak_f1600
    jmp .sq_lp

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: keccak_oneshot(rdi=in, rsi=in_len, rdx=out, rcx=out_len, r8d=rate, r9b=dom)
keccak_oneshot:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 208                ; [0..199] state200, [200] dom (40+8+208=256, 16B aligned)
    mov r12, rdi                ; in
    mov r13, rsi                ; in_len
    mov r14, rdx                ; out
    mov r15, rcx                ; out_len
    mov ebx, r8d                ; rate
    mov [rsp + 200], r9b        ; dom

    mov rdi, rsp
    mov esi, 200
    call mem_zero

    mov rdi, rsp
    xor esi, esi
    mov edx, ebx
    mov rcx, r12
    mov r8,  r13
    call keccak_absorb

    mov rdi, rsp
    mov esi, eax
    mov edx, ebx
    mov cl, [rsp + 200]
    mov r8,  r14
    mov r9,  r15
    call keccak_finalize_squeeze

    add rsp, 208
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sha3_256(rdi=in, rsi=len, rdx=out32)
sha3_256:
    mov ecx, 32
    mov r8d, 136
    mov r9d, 0x06
    jmp keccak_oneshot

; sha3_512(rdi=in, rsi=len, rdx=out64)
sha3_512:
    mov ecx, 64
    mov r8d, 72
    mov r9d, 0x06
    jmp keccak_oneshot

; shake128(rdi=in, rsi=len, rdx=out, rcx=out_len)
shake128:
    mov r8d, 168
    mov r9d, 0x1F
    jmp keccak_oneshot

; shake256(rdi=in, rsi=len, rdx=out, rcx=out_len)
shake256:
    mov r8d, 136
    mov r9d, 0x1F
    jmp keccak_oneshot

; Internal: keccak_2part(rdi=in1, rsi=len1, rdx=in2, rcx=len2, r8=out, r9=out_len,
;                        [rsp+8]=rate, [rsp+16]=dom)
keccak_2part:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 216                ; 48+8+216=272 (16B aligned). [0..199]=state, [200]=in2, [208]=len2

    mov r12, rdi                ; in1
    mov r13, rsi                ; len1
    mov [rsp + 200], rdx        ; in2
    mov [rsp + 208], rcx        ; len2
    mov r14, r8                 ; out
    mov r15, r9                 ; out_len
    mov ebx, [rbp + 16]         ; rate

    mov rdi, rsp
    mov esi, 200
    call mem_zero

    mov rdi, rsp
    xor esi, esi
    mov edx, ebx
    mov rcx, r12
    mov r8,  r13
    call keccak_absorb

    mov rdi, rsp
    mov esi, eax
    mov edx, ebx
    mov rcx, [rsp + 200]
    mov r8,  [rsp + 208]
    call keccak_absorb

    mov rdi, rsp
    mov esi, eax
    mov edx, ebx
    mov cl, byte [rbp + 24]     ; dom
    mov r8,  r14
    mov r9,  r15
    call keccak_finalize_squeeze

    add rsp, 216
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


; ============================================================================
; SECTION 2: FIPS 203 ML-KEM-768 Polynomial & NTT Primitives
; Polynomial representation: uint16[256] in canonical range [0, 3328].
; ============================================================================

; Internal: mlkem_ntt(rdi=poly) - FIPS 203 Algorithm 9 (in-place)
mlkem_ntt:
    push rbx
    push r12
    push r13
    push r14
    push r15

    lea r8, [rel mlkem_zetas]
    mov r9d, 1                  ; i = 1
    mov r10d, 128               ; len = 128
.len_lp:
    xor r11d, r11d              ; start = 0
.start_lp:
    movzx r12d, word [r8 + r9*2] ; zeta = zetas[i]
    inc r9d
    mov r13d, r11d              ; j = start
    lea r14d, [r11d + r10d]     ; end = start + len
.j_lp:
    lea r15d, [r13d + r10d]     ; j + len
    movzx eax, word [rdi + r15*2]
    imul eax, r12d              ; zeta * f[j + len]
    MOD_Q_EAX                   ; eax = t in [0, 3328]
    mov ecx, eax                ; t

    movzx ebx, word [rdi + r13*2] ; f[j]
    ; f[j + len] = (f[j] - t) mod q
    mov eax, ebx
    sub eax, ecx
    lea edx, [eax + MLKEM_Q]
    test eax, eax
    cmovs eax, edx
    mov [rdi + r15*2], ax

    ; f[j] = (f[j] + t) mod q
    lea eax, [ebx + ecx]
    lea edx, [eax - MLKEM_Q]
    test edx, edx
    cmovns eax, edx
    mov [rdi + r13*2], ax

    inc r13d
    cmp r13d, r14d
    jb .j_lp

    lea r11d, [r11d + r10d*2]
    cmp r11d, 256
    jb .start_lp

    shr r10d, 1
    cmp r10d, 2
    jae .len_lp

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: mlkem_inv_ntt(rdi=poly) - FIPS 203 Algorithm 10 (in-place)
mlkem_inv_ntt:
    push rbx
    push r12
    push r13
    push r14
    push r15

    lea r8, [rel mlkem_zetas]
    mov r9d, 127                ; i = 127
    mov r10d, 2                 ; len = 2
.len_lp:
    xor r11d, r11d              ; start = 0
.start_lp:
    movzx r12d, word [r8 + r9*2] ; zeta = zetas[i]
    dec r9d
    mov r13d, r11d              ; j = start
    lea r14d, [r11d + r10d]     ; end = start + len
.j_lp:
    lea r15d, [r13d + r10d]     ; j + len
    movzx ebx, word [rdi + r13*2] ; t = f[j]
    movzx ecx, word [rdi + r15*2] ; u = f[j + len]

    ; f[j] = (t + u) mod q
    lea eax, [ebx + ecx]
    lea edx, [eax - MLKEM_Q]
    test edx, edx
    cmovns eax, edx
    mov [rdi + r13*2], ax

    ; f[j + len] = (zeta * ((u - t) mod q)) mod q
    mov eax, ecx
    sub eax, ebx
    lea edx, [eax + MLKEM_Q]
    test eax, eax
    cmovs eax, edx
    imul eax, r12d
    MOD_Q_EAX
    mov [rdi + r15*2], ax

    inc r13d
    cmp r13d, r14d
    jb .j_lp

    lea r11d, [r11d + r10d*2]
    cmp r11d, 256
    jb .start_lp

    shl r10d, 1
    cmp r10d, 128
    jbe .len_lp

    ; Final scale by 3303 = 128^(-1) mod 3329
    xor ecx, ecx
.scale_lp:
    movzx eax, word [rdi + rcx*2]
    imul eax, 3303
    MOD_Q_EAX
    mov [rdi + rcx*2], ax
    inc ecx
    cmp ecx, 256
    jb .scale_lp

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: mlkem_mul_ntts_acc(rdi=acc, rsi=f_hat, rdx=g_hat)
; Computes acc += MultiplyNTTs(f_hat, g_hat) mod q (FIPS 203 Algorithms 11 & 12)
mlkem_mul_ntts_acc:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r8, rdx                 ; g_hat
    lea r9, [rel mlkem_gammas]
    xor ecx, ecx                ; i = 0..127
.lp:
    movzx r10d, word [rsi + rcx*4 + 0] ; a0
    movzx r11d, word [rsi + rcx*4 + 2] ; a1
    movzx r12d, word [r8  + rcx*4 + 0] ; b0
    movzx r13d, word [r8  + rcx*4 + 2] ; b1
    movzx r14d, word [r9  + rcx*2]     ; gamma

    ; c0 = (a0*b0 + ((a1*b1) mod q)*gamma) mod q
    mov eax, r11d
    imul eax, r13d
    MOD_Q_EAX                   ; (a1*b1) mod q
    imul eax, r14d              ; * gamma (< 3329^2)
    mov ebx, r10d
    imul ebx, r12d              ; a0*b0 (< 3329^2)
    add eax, ebx                ; < 2 * 3329^2
    movzx ebx, word [rdi + rcx*4 + 0]
    add eax, ebx
    MOD_Q_EAX
    mov [rdi + rcx*4 + 0], ax

    ; c1 = (a0*b1 + a1*b0) mod q
    mov eax, r10d
    imul eax, r13d
    mov ebx, r11d
    imul ebx, r12d
    add eax, ebx
    movzx ebx, word [rdi + rcx*4 + 2]
    add eax, ebx
    MOD_Q_EAX
    mov [rdi + rcx*4 + 2], ax

    inc ecx
    cmp ecx, 128
    jb .lp

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: mlkem_poly_add(rdi=dst, rsi=a, rdx=b) - dst = (a + b) mod q
mlkem_poly_add:
    xor ecx, ecx
.lp:
    movzx eax, word [rsi + rcx*2]
    movzx r8d, word [rdx + rcx*2]
    add eax, r8d
    lea r9d, [eax - MLKEM_Q]
    test r9d, r9d
    cmovns eax, r9d
    mov [rdi + rcx*2], ax
    inc ecx
    cmp ecx, 256
    jb .lp
    ret

; Internal: mlkem_poly_sub(rdi=dst, rsi=a, rdx=b) - dst = (a - b) mod q
mlkem_poly_sub:
    xor ecx, ecx
.lp:
    movzx eax, word [rsi + rcx*2]
    movzx r8d, word [rdx + rcx*2]
    sub eax, r8d
    lea r9d, [eax + MLKEM_Q]
    test eax, eax
    cmovs eax, r9d
    mov [rdi + rcx*2], ax
    inc ecx
    cmp ecx, 256
    jb .lp
    ret

; Internal: mlkem_sample_ntt_xof(rdi=rho32, esi=b1, edx=b2, rcx=out_poly)
; FIPS 203 Algorithm 7: SampleNTT(SHAKE128(rho || b1 || b2))
mlkem_sample_ntt_xof:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 240                ; [0..199]=st200, [200..233]=seed34 (48+240=288, 16B aligned)

    mov r12, rdi                ; rho32
    mov r13b, sil               ; b1
    mov r14b, dl                ; b2
    mov r15, rcx                ; out_poly

    ; Copy seed34
    lea rdi, [rsp + 200]
    mov rsi, r12
    mov edx, 32
    call mem_copy
    mov [rsp + 232], r13b
    mov [rsp + 233], r14b

    ; Initialize SHAKE128 sponge (rate 168, dom 0x1F)
    mov rdi, rsp
    mov esi, 200
    call mem_zero

    mov rdi, rsp
    xor esi, esi
    mov edx, 168
    lea rcx, [rsp + 200]
    mov r8d, 34
    call keccak_absorb

    xor byte [rsp + rax], 0x1F
    xor byte [rsp + 167], 0x80

    xor ebx, ebx                ; j = 0 (count of accepted coefficients)
.blk_lp:
    mov rdi, rsp
    call keccak_f1600
    xor ecx, ecx                ; pos = 0..165 step 3 (168 = 56 * 3!)
.trio_lp:
    movzx eax, byte [rsp + rcx + 0]
    movzx edx, byte [rsp + rcx + 1]
    movzx r8d, byte [rsp + rcx + 2]

    ; d1 = b0 | ((b1 & 0x0F) << 8)
    mov r9d, edx
    and r9d, 0x0F
    shl r9d, 8
    or  r9d, eax
    cmp r9d, MLKEM_Q
    jae .try_d2
    mov [r15 + rbx*2], r9w
    inc ebx
    cmp ebx, 256
    jae .done

.try_d2:
    ; d2 = (b1 >> 4) | (b2 << 4)
    shr edx, 4
    shl r8d, 4
    or  edx, r8d
    cmp edx, MLKEM_Q
    jae .next_trio
    mov [r15 + rbx*2], dx
    inc ebx
    cmp ebx, 256
    jae .done

.next_trio:
    add ecx, 3
    cmp ecx, 168
    jb .trio_lp
    jmp .blk_lp

.done:
    add rsp, 240
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: mlkem_sample_cbd2(rdi=seed32, sil=nonce_byte, rdx=out_poly)
; Computes SamplePolyCBD_2(SHAKE256(seed32 || nonce_byte, 128)) (FIPS 203 Alg 8)
mlkem_sample_cbd2:
    push rbx
    push r12
    push r13
    sub rsp, 176                ; [0..127]=prf_buf, [128..160]=in33 (24+8+176=208, 16B aligned)

    mov rbx, rdi                ; seed32
    mov r13b, sil               ; nonce
    mov r12, rdx                ; out_poly

    lea rdi, [rsp + 128]
    mov rsi, rbx
    mov edx, 32
    call mem_copy
    mov [rsp + 160], r13b

    lea rdi, [rsp + 128]
    mov esi, 33
    mov rdx, rsp
    mov ecx, 128
    call shake256

    ; Decode 128 bytes -> 256 nibbles -> 256 coeffs in {-2,-1,0,1,2} mod 3329
    xor ecx, ecx                ; byte idx 0..127
.lp:
    movzx eax, byte [rsp + rcx]

    ; Low nibble -> poly[2*ecx]
    mov edx, eax
    and edx, 1
    mov r8d, eax
    shr r8d, 1
    and r8d, 1
    add edx, r8d                ; x = bit0 + bit1

    mov r8d, eax
    shr r8d, 2
    and r8d, 1
    mov r9d, eax
    shr r9d, 3
    and r9d, 1
    add r8d, r9d                ; y = bit2 + bit3

    sub edx, r8d
    lea r9d, [edx + MLKEM_Q]
    test edx, edx
    cmovs edx, r9d
    mov [r12 + rcx*4 + 0], dx

    ; High nibble -> poly[2*ecx + 1]
    shr eax, 4
    mov edx, eax
    and edx, 1
    mov r8d, eax
    shr r8d, 1
    and r8d, 1
    add edx, r8d

    mov r8d, eax
    shr r8d, 2
    and r8d, 1
    mov r9d, eax
    shr r9d, 3
    and r9d, 1
    add r8d, r9d

    sub edx, r8d
    lea r9d, [edx + MLKEM_Q]
    test edx, edx
    cmovs edx, r9d
    mov [r12 + rcx*4 + 2], dx

    inc ecx
    cmp ecx, 128
    jb .lp

    add rsp, 176
    pop r13
    pop r12
    pop rbx
    ret


; ============================================================================
; SECTION 3: ByteEncode / ByteDecode & Compress / Decompress (FIPS 203)
; ============================================================================

; Internal: mlkem_encode12(rdi=poly, rsi=out384)
mlkem_encode12:
    xor ecx, ecx                ; pair idx 0..127
.lp:
    movzx eax, word [rdi + rcx*4 + 0]
    movzx edx, word [rdi + rcx*4 + 2]
    lea r8, [rcx + rcx*2]       ; 3*i
    mov [rsi + r8 + 0], al
    shr eax, 8
    mov r9d, edx
    shl r9d, 4
    or  eax, r9d
    mov [rsi + r8 + 1], al
    shr edx, 4
    mov [rsi + r8 + 2], dl
    inc ecx
    cmp ecx, 128
    jb .lp
    ret

; Internal: mlkem_decode12(rdi=in384, rsi=poly)
mlkem_decode12:
    xor ecx, ecx                ; pair idx 0..127
.lp:
    lea r8, [rcx + rcx*2]
    movzx eax, byte [rdi + r8 + 0]
    movzx edx, byte [rdi + r8 + 1]
    movzx r9d, byte [rdi + r8 + 2]

    mov r10d, edx
    and r10d, 0x0F
    shl r10d, 8
    or  eax, r10d
    lea r10d, [eax - MLKEM_Q]
    test r10d, r10d
    cmovns eax, r10d
    mov [rsi + rcx*4 + 0], ax

    shr edx, 4
    shl r9d, 4
    or  edx, r9d
    lea r10d, [edx - MLKEM_Q]
    test r10d, r10d
    cmovns edx, r10d
    mov [rsi + rcx*4 + 2], dx

    inc ecx
    cmp ecx, 128
    jb .lp
    ret

; Internal: mlkem_compress_val(eax=x in [0,3328], cl=d in {1,4,10}, r10d=mask) -> eax
; Computes floor(((x << d) + 1664) / 3329) & mask in constant time. Clobbers rdx, r11.
%macro COMPRESS_EAX 2
    ; %1 = shift d (1, 4, or 10), %2 = mask ((1<<d)-1)
    shl eax, %1
    add eax, 1664
    mov r11d, eax               ; v
    imul rax, rax, MLKEM_MOD_MAGIC
    shr rax, 36                 ; q_est
    imul edx, eax, MLKEM_Q
    sub r11d, edx               ; rem = v - q_est * q
    cmp r11d, MLKEM_Q
    cmc                         ; CF = 1 iff rem >= 3329
    adc eax, 0
    and eax, %2
%endmacro

; Internal: mlkem_encode10_compress(rdi=poly, rsi=out320)
mlkem_encode10_compress:
    push rbx
    push r12
    push r13
    xor ecx, ecx                ; group of 4 coeffs: 0..63
.lp:
    ; Compress 4 coeffs into r8d, r9d, r12d, r13d
    movzx eax, word [rdi + rcx*8 + 0]
    COMPRESS_EAX 10, 0x3FF
    mov r8d, eax

    movzx eax, word [rdi + rcx*8 + 2]
    COMPRESS_EAX 10, 0x3FF
    mov r9d, eax

    movzx eax, word [rdi + rcx*8 + 4]
    COMPRESS_EAX 10, 0x3FF
    mov r12d, eax

    movzx eax, word [rdi + rcx*8 + 6]
    COMPRESS_EAX 10, 0x3FF
    mov r13d, eax

    ; Pack 4 x 10-bit -> 5 bytes at rsi + 5*rcx
    lea rbx, [rcx + rcx*4]
    mov [rsi + rbx + 0], r8b
    shr r8d, 8
    mov eax, r9d
    shl eax, 2
    or  eax, r8d
    mov [rsi + rbx + 1], al
    shr r9d, 6
    mov eax, r12d
    shl eax, 4
    or  eax, r9d
    mov [rsi + rbx + 2], al
    shr r12d, 4
    mov eax, r13d
    shl eax, 6
    or  eax, r12d
    mov [rsi + rbx + 3], al
    shr r13d, 2
    mov [rsi + rbx + 4], r13b

    inc ecx
    cmp ecx, 64
    jb .lp

    pop r13
    pop r12
    pop rbx
    ret

; Internal: mlkem_decode10_decompress(rdi=in320, rsi=poly)
mlkem_decode10_decompress:
    push rbx
    xor ecx, ecx                ; group of 4: 0..63
.lp:
    lea rbx, [rcx + rcx*4]      ; 5*i
    movzx r8d,  byte [rdi + rbx + 0]
    movzx r9d,  byte [rdi + rbx + 1]
    movzx r10d, byte [rdi + rbx + 2]
    movzx r11d, byte [rdi + rbx + 3]
    movzx edx,  byte [rdi + rbx + 4]

    ; t0 = (b0 | (b1 << 8)) & 0x3FF -> Decompress_10 = (t*3329 + 512) >> 10
    mov eax, r9d
    shl eax, 8
    or  eax, r8d
    and eax, 0x3FF
    imul eax, MLKEM_Q
    add eax, 512
    shr eax, 10
    mov [rsi + rcx*8 + 0], ax

    ; t1 = ((b1 >> 2) | (b2 << 6)) & 0x3FF
    mov eax, r9d
    shr eax, 2
    mov r8d, r10d
    shl r8d, 6
    or  eax, r8d
    and eax, 0x3FF
    imul eax, MLKEM_Q
    add eax, 512
    shr eax, 10
    mov [rsi + rcx*8 + 2], ax

    ; t2 = ((b2 >> 4) | (b3 << 4)) & 0x3FF
    mov eax, r10d
    shr eax, 4
    mov r8d, r11d
    shl r8d, 4
    or  eax, r8d
    and eax, 0x3FF
    imul eax, MLKEM_Q
    add eax, 512
    shr eax, 10
    mov [rsi + rcx*8 + 4], ax

    ; t3 = ((b3 >> 6) | (b4 << 2)) & 0x3FF
    mov eax, r11d
    shr eax, 6
    shl edx, 2
    or  eax, edx
    and eax, 0x3FF
    imul eax, MLKEM_Q
    add eax, 512
    shr eax, 10
    mov [rsi + rcx*8 + 6], ax

    inc ecx
    cmp ecx, 64
    jb .lp
    pop rbx
    ret

; Internal: mlkem_encode4_compress(rdi=poly, rsi=out128)
mlkem_encode4_compress:
    xor ecx, ecx                ; pair 0..127
.lp:
    movzx eax, word [rdi + rcx*4 + 0]
    COMPRESS_EAX 4, 0x0F
    mov r8d, eax
    movzx eax, word [rdi + rcx*4 + 2]
    COMPRESS_EAX 4, 0x0F
    shl eax, 4
    or  eax, r8d
    mov [rsi + rcx], al
    inc ecx
    cmp ecx, 128
    jb .lp
    ret

; Internal: mlkem_decode4_decompress(rdi=in128, rsi=poly)
mlkem_decode4_decompress:
    xor ecx, ecx                ; byte 0..127
.lp:
    movzx edx, byte [rdi + rcx]
    mov eax, edx
    and eax, 0x0F
    imul eax, MLKEM_Q
    add eax, 8
    shr eax, 4
    mov [rsi + rcx*4 + 0], ax

    shr edx, 4
    imul edx, MLKEM_Q
    add edx, 8
    shr edx, 4
    mov [rsi + rcx*4 + 2], dx

    inc ecx
    cmp ecx, 128
    jb .lp
    ret

; Internal: mlkem_encode1_compress(rdi=poly, rsi=out32)
mlkem_encode1_compress:
    push rbx
    xor ecx, ecx                ; byte 0..31
.byte_lp:
    xor r8d, r8d                ; accum byte
    xor ebx, ebx                ; bit 0..7
.bit_lp:
    lea edx, [ecx*8 + ebx]
    movzx eax, word [rdi + rdx*2]
    COMPRESS_EAX 1, 1
    push rcx
    mov ecx, ebx
    shl eax, cl
    pop rcx
    or  r8d, eax
    inc ebx
    cmp ebx, 8
    jb .bit_lp
    mov [rsi + rcx], r8b
    inc ecx
    cmp ecx, 32
    jb .byte_lp
    pop rbx
    ret

; Internal: mlkem_decode1_decompress(rdi=in32, rsi=poly)
mlkem_decode1_decompress:
    xor ecx, ecx                ; byte 0..31
.byte_lp:
    movzx r8d, byte [rdi + rcx]
    xor edx, edx                ; bit 0..7
.bit_lp:
    mov eax, r8d
    and eax, 1
    imul eax, 1665              ; Decompress_1(1) = 1665, Decompress_1(0) = 0
    lea r9d, [ecx*8 + edx]
    mov [rsi + r9*2], ax
    shr r8d, 1
    inc edx
    cmp edx, 8
    jb .bit_lp
    inc ecx
    cmp ecx, 32
    jb .byte_lp
    ret


; ============================================================================
; SECTION 4: K-PKE & ML-KEM-768 Algorithms (FIPS 203 Algorithms 13-18)
; ============================================================================

; Internal: kpke_encrypt(rdi=ek1184, rsi=m32, rdx=r32, rcx=ct1088_out)
; FIPS 203 Algorithm 14
kpke_encrypt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout (5192 bytes: 48+8+5192 = 5248 = 16*328):
    ;   [rsp + 0..1535]    : t_hat[3] (1536B)
    ;   [rsp + 1536..3071] : y_hat[3] (1536B)
    ;   [rsp + 3072..3583] : acc (512B)
    ;   [rsp + 3584..4095] : a_hat (512B)
    ;   [rsp + 4096..4607] : e_poly (512B)
    ;   [rsp + 4608..5119] : mu_poly (512B)
    ;   [rsp + 5120]       : ek1184
    ;   [rsp + 5128]       : m32
    ;   [rsp + 5136]       : r32
    ;   [rsp + 5144]       : ct1088_out
    ;   [rsp + 5152]       : rho_ptr (ek + 1152)
    sub rsp, 5192

    mov [rsp + 5120], rdi
    mov [rsp + 5128], rsi
    mov [rsp + 5136], rdx
    mov [rsp + 5144], rcx
    lea rax, [rdi + 1152]
    mov [rsp + 5152], rax       ; rho

    ; 1. Decode t_hat[0..2] from ek[0..1151]
    xor r12d, r12d
.dec_t:
    imul eax, r12d, 384
    mov rdi, [rsp + 5120]
    add rdi, rax
    imul eax, r12d, MLKEM_POLY_SZ
    lea rsi, [rsp + rax]
    call mlkem_decode12
    inc r12d
    cmp r12d, 3
    jb .dec_t

    ; 2. Sample y_hat[0..2] = NTT(SamplePolyCBD_2(PRF(r, 0..2)))
    xor r12d, r12d
.samp_y:
    mov rdi, [rsp + 5136]
    mov esi, r12d
    imul eax, r12d, MLKEM_POLY_SZ
    lea rdx, [rsp + 1536 + rax]
    call mlkem_sample_cbd2
    imul eax, r12d, MLKEM_POLY_SZ
    lea rdi, [rsp + 1536 + rax]
    call mlkem_ntt
    inc r12d
    cmp r12d, 3
    jb .samp_y

    ; 3. For i = 0..2: u[i] = InvNTT(sum_j A_hat[j,i] * y_hat[j]) + e1[i], encode c1[i]
    xor r12d, r12d              ; i = 0..2
.u_i_lp:
    lea rdi, [rsp + 3072]       ; acc = 0
    mov esi, MLKEM_POLY_SZ
    call mem_zero

    xor r13d, r13d              ; j = 0..2
.u_j_lp:
    ; A_hat^T[i,j] = A_hat[j,i] = SampleNTT(rho || i || j)
    mov rdi, [rsp + 5152]       ; rho
    mov esi, r12d               ; i (first byte!)
    mov edx, r13d               ; j (second byte!)
    lea rcx, [rsp + 3584]       ; a_hat
    call mlkem_sample_ntt_xof

    lea rdi, [rsp + 3072]       ; acc
    lea rsi, [rsp + 3584]       ; a_hat
    imul eax, r13d, MLKEM_POLY_SZ
    lea rdx, [rsp + 1536 + rax] ; y_hat[j]
    call mlkem_mul_ntts_acc

    inc r13d
    cmp r13d, 3
    jb .u_j_lp

    ; InvNTT(acc)
    lea rdi, [rsp + 3072]
    call mlkem_inv_ntt

    ; Sample e1[i] with nonce 3 + i
    mov rdi, [rsp + 5136]
    lea esi, [r12d + 3]
    lea rdx, [rsp + 4096]
    call mlkem_sample_cbd2

    ; u[i] = acc + e1[i]
    lea rdi, [rsp + 3072]
    lea rsi, [rsp + 3072]
    lea rdx, [rsp + 4096]
    call mlkem_poly_add

    ; c1[i] = ByteEncode_10(Compress_10(u[i])) -> ct + i*320
    lea rdi, [rsp + 3072]
    imul eax, r12d, 320
    mov rsi, [rsp + 5144]
    add rsi, rax
    call mlkem_encode10_compress

    inc r12d
    cmp r12d, 3
    jb .u_i_lp

    ; 4. v = InvNTT(sum_j t_hat[j] * y_hat[j]) + e2 + Decompress_1(ByteDecode_1(m))
    lea rdi, [rsp + 3072]
    mov esi, MLKEM_POLY_SZ
    call mem_zero

    xor r13d, r13d
.v_lp:
    lea rdi, [rsp + 3072]
    imul eax, r13d, MLKEM_POLY_SZ
    lea rsi, [rsp + rax]        ; t_hat[j]
    lea rdx, [rsp + 1536 + rax] ; y_hat[j]
    call mlkem_mul_ntts_acc
    inc r13d
    cmp r13d, 3
    jb .v_lp

    lea rdi, [rsp + 3072]
    call mlkem_inv_ntt

    ; e2 = SamplePolyCBD_2(PRF(r, 6))
    mov rdi, [rsp + 5136]
    mov esi, 6
    lea rdx, [rsp + 4096]
    call mlkem_sample_cbd2

    lea rdi, [rsp + 3072]
    lea rsi, [rsp + 3072]
    lea rdx, [rsp + 4096]
    call mlkem_poly_add

    ; mu = Decompress_1(ByteDecode_1(m32))
    mov rdi, [rsp + 5128]
    lea rsi, [rsp + 4608]
    call mlkem_decode1_decompress

    lea rdi, [rsp + 3072]
    lea rsi, [rsp + 3072]
    lea rdx, [rsp + 4608]
    call mlkem_poly_add

    ; c2 = ByteEncode_4(Compress_4(v)) -> ct + 960
    lea rdi, [rsp + 3072]
    mov rsi, [rsp + 5144]
    add rsi, 960
    call mlkem_encode4_compress

    ; Wipe ephemeral polynomials
    mov rdi, rsp
    mov esi, 5120
    call mem_zero

    add rsp, 5192
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: kpke_decrypt(rdi=dk_pke1152, rsi=ct1088, rdx=m32_out)
; FIPS 203 Algorithm 15
kpke_decrypt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout (2088 bytes: 48+8+2088 = 2144 = 16*134):
    ;   [rsp + 0..511]     : acc (512B)
    ;   [rsp + 512..1023]  : u_poly (512B)
    ;   [rsp + 1024..1535] : s_poly (512B)
    ;   [rsp + 1536..2047] : v_poly (512B)
    ;   [rsp + 2048]       : dk_pke
    ;   [rsp + 2056]       : ct
    ;   [rsp + 2064]       : m32_out
    sub rsp, 2088

    mov [rsp + 2048], rdi
    mov [rsp + 2056], rsi
    mov [rsp + 2064], rdx

    ; acc = 0
    mov rdi, rsp
    mov esi, MLKEM_POLY_SZ
    call mem_zero

    ; For j = 0..2: acc += MultiplyNTTs(s_hat[j], NTT(Decompress_10(ByteDecode_10(c1[j]))))
    xor r12d, r12d
.lp:
    imul eax, r12d, 320
    mov rdi, [rsp + 2056]
    add rdi, rax
    lea rsi, [rsp + 512]        ; u_poly
    call mlkem_decode10_decompress

    lea rdi, [rsp + 512]
    call mlkem_ntt

    imul eax, r12d, 384
    mov rdi, [rsp + 2048]
    add rdi, rax
    lea rsi, [rsp + 1024]       ; s_poly
    call mlkem_decode12

    mov rdi, rsp                ; acc
    lea rsi, [rsp + 1024]       ; s_hat[j]
    lea rdx, [rsp + 512]        ; NTT(u[j])
    call mlkem_mul_ntts_acc

    inc r12d
    cmp r12d, 3
    jb .lp

    ; InvNTT(acc)
    mov rdi, rsp
    call mlkem_inv_ntt

    ; v = Decompress_4(ByteDecode_4(ct + 960))
    mov rdi, [rsp + 2056]
    add rdi, 960
    lea rsi, [rsp + 1536]
    call mlkem_decode4_decompress

    ; w = v - InvNTT(acc)
    lea rdi, [rsp + 1536]
    lea rsi, [rsp + 1536]
    mov rdx, rsp
    call mlkem_poly_sub

    ; m = ByteEncode_1(Compress_1(w))
    lea rdi, [rsp + 1536]
    mov rsi, [rsp + 2064]
    call mlkem_encode1_compress

    ; Wipe secret polynomials
    mov rdi, rsp
    mov esi, 2048
    call mem_zero

    add rsp, 2088
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; mlkem768_keygen(rdi=seed64, rsi=ek1184_out, rdx=dk2400_out)
; FIPS 203 Algorithms 13 & 16: seed64 = d[0..31] || z[32..63], G(d || 0x03)
; ----------------------------------------------------------------------------
mlkem768_keygen:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout (3224 bytes: 48+8+3224 = 3280 = 16*205):
    ;   [rsp + 0..1535]    : s_hat[3] (1536B)
    ;   [rsp + 1536..2047] : acc_poly (512B)
    ;   [rsp + 2048..2559] : a_hat (512B)
    ;   [rsp + 2560..3071] : e_poly (512B)
    ;   [rsp + 3072..3135] : rho[32] || sigma[32]
    ;   [rsp + 3136..3168] : d_k[33] = d[32] || 0x03
    ;   [rsp + 3176]       : seed64
    ;   [rsp + 3184]       : ek1184_out
    ;   [rsp + 3192]       : dk2400_out
    sub rsp, 3224

    mov [rsp + 3176], rdi
    mov [rsp + 3184], rsi
    mov [rsp + 3192], rdx

    ; 1. (rho, sigma) = G(d || 0x03) = SHA3-512(d[0..31] || 0x03)
    lea rdi, [rsp + 3136]
    mov rsi, [rsp + 3176]
    mov edx, 32
    call mem_copy
    mov byte [rsp + 3168], MLKEM_K ; domain separator k = 3 (FIPS 203 Alg 13!)

    lea rdi, [rsp + 3136]
    mov esi, 33
    lea rdx, [rsp + 3072]       ; rho[32] || sigma[32]
    call sha3_512

    ; 2. Sample s_hat[0..2] = NTT(SamplePolyCBD_2(PRF(sigma, 0..2)))
    ;    and write dk_pke = ByteEncode_12(s_hat[0..2]) directly into dk[0..1151]
    xor r12d, r12d
.samp_s:
    lea rdi, [rsp + 3104]       ; sigma
    mov esi, r12d
    imul eax, r12d, MLKEM_POLY_SZ
    lea rdx, [rsp + rax]
    call mlkem_sample_cbd2

    imul eax, r12d, MLKEM_POLY_SZ
    lea rdi, [rsp + rax]
    call mlkem_ntt

    imul eax, r12d, MLKEM_POLY_SZ
    lea rdi, [rsp + rax]
    imul edx, r12d, 384
    mov rsi, [rsp + 3192]       ; dk_out + i*384
    add rsi, rdx
    call mlkem_encode12

    inc r12d
    cmp r12d, 3
    jb .samp_s

    ; 3. For i = 0..2: t_hat[i] = NTT(e[i]) + sum_j A_hat[i,j] * s_hat[j]
    ;    and write ByteEncode_12(t_hat[i]) directly into ek[i*384]
    xor r12d, r12d              ; i = 0..2
.t_i_lp:
    ; e_hat[i] = NTT(SamplePolyCBD_2(PRF(sigma, 3 + i))) -> acc_poly
    lea rdi, [rsp + 3104]       ; sigma
    lea esi, [r12d + 3]
    lea rdx, [rsp + 1536]       ; acc_poly
    call mlkem_sample_cbd2
    lea rdi, [rsp + 1536]
    call mlkem_ntt

    xor r13d, r13d              ; j = 0..2
.t_j_lp:
    ; A_hat[i,j] = SampleNTT(rho || j || i)
    lea rdi, [rsp + 3072]       ; rho
    mov esi, r13d               ; j (first byte!)
    mov edx, r12d               ; i (second byte!)
    lea rcx, [rsp + 2048]       ; a_hat
    call mlkem_sample_ntt_xof

    lea rdi, [rsp + 1536]       ; acc_poly
    lea rsi, [rsp + 2048]       ; a_hat
    imul eax, r13d, MLKEM_POLY_SZ
    lea rdx, [rsp + rax]        ; s_hat[j]
    call mlkem_mul_ntts_acc

    inc r13d
    cmp r13d, 3
    jb .t_j_lp

    ; Encode t_hat[i] into ek + i*384
    lea rdi, [rsp + 1536]
    imul eax, r12d, 384
    mov rsi, [rsp + 3184]
    add rsi, rax
    call mlkem_encode12

    inc r12d
    cmp r12d, 3
    jb .t_i_lp

    ; 4. Append rho to ek[1152..1183]
    mov rdi, [rsp + 3184]
    add rdi, 1152
    lea rsi, [rsp + 3072]
    mov edx, 32
    call mem_copy

    ; 5. Build remainder of dk:
    ;    dk[1152..2335] = ek (1184B)
    ;    dk[2336..2367] = H(ek) = SHA3-256(ek) (32B)
    ;    dk[2368..2399] = z = seed64[32..63] (32B)
    mov rdi, [rsp + 3192]
    add rdi, 1152
    mov rsi, [rsp + 3184]
    mov edx, 1184
    call mem_copy

    mov rdi, [rsp + 3184]
    mov esi, 1184
    mov rdx, [rsp + 3192]
    add rdx, 2336
    call sha3_256

    mov rdi, [rsp + 3192]
    add rdi, 2368
    mov rsi, [rsp + 3176]
    add rsi, 32
    mov edx, 32
    call mem_copy

    ; Wipe secret stack material
    mov rdi, rsp
    mov esi, 3176
    call mem_zero

    add rsp, 3224
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; mlkem768_encaps(rdi=ek1184, rsi=m32, rdx=ct1088_out, rcx=ss32_out)
; FIPS 203 Algorithm 17
; ----------------------------------------------------------------------------
mlkem768_encaps:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout (168 bytes: 48+8+168 = 224 = 16*14):
    ;   [rsp + 0..63]   : m[32] || H(ek)[32]
    ;   [rsp + 64..127] : K[32] || r[32]
    ;   [rsp + 128]     : ek1184
    ;   [rsp + 136]     : m32
    ;   [rsp + 144]     : ct1088_out
    ;   [rsp + 152]     : ss32_out
    sub rsp, 168

    mov [rsp + 128], rdi
    mov [rsp + 136], rsi
    mov [rsp + 144], rdx
    mov [rsp + 152], rcx

    ; 1. Build m || H(ek)
    mov rdi, rsp
    ; rsi = m32
    mov edx, 32
    call mem_copy

    mov rdi, [rsp + 128]
    mov esi, 1184
    lea rdx, [rsp + 32]
    call sha3_256

    ; 2. (K, r) = G(m || H(ek)) = SHA3-512(64B)
    mov rdi, rsp
    mov esi, 64
    lea rdx, [rsp + 64]
    call sha3_512

    ; 3. ct = K-PKE.Encrypt(ek, m, r)
    mov rdi, [rsp + 128]
    mov rsi, [rsp + 136]
    lea rdx, [rsp + 96]         ; r
    mov rcx, [rsp + 144]        ; ct_out
    call kpke_encrypt

    ; 4. ss = K
    mov rdi, [rsp + 152]
    lea rsi, [rsp + 64]
    mov edx, 32
    call mem_copy

    ; Wipe stack
    mov rdi, rsp
    mov esi, 128
    call mem_zero

    add rsp, 168
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; mlkem768_decaps(rdi=dk2400, rsi=ct1088, rdx=ss32_out)
; FIPS 203 Algorithm 18 (constant-time comparison + implicit rejection J(z||ct))
; ----------------------------------------------------------------------------
mlkem768_decaps:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout (1288 bytes: 48+8+1288 = 1344 = 16*84):
    ;   [rsp + 0..15]      : stack arg slots for keccak_2part
    ;   [rsp + 16..1103]   : ct_prime[1088]
    ;   [rsp + 1104..1167] : m_prime[32] || h[32]
    ;   [rsp + 1168..1231] : K_prime[32] || r_prime[32]
    ;   [rsp + 1232..1263] : K_bar[32]
    ;   [rsp + 1264]       : dk2400
    ;   [rsp + 1272]       : ct1088
    ;   [rsp + 1280]       : ss32_out
    sub rsp, 1288

    mov [rsp + 1264], rdi
    mov [rsp + 1272], rsi
    mov [rsp + 1280], rdx

    ; 1. m' = K-PKE.Decrypt(dk[0..1151], ct)
    ; rdi = dk, rsi = ct
    lea rdx, [rsp + 1104]       ; m_prime
    call kpke_decrypt

    ; 2. (K', r') = G(m' || h) where h = dk[2336..2367]
    lea rdi, [rsp + 1136]
    mov rsi, [rsp + 1264]
    add rsi, 2336
    mov edx, 32
    call mem_copy

    lea rdi, [rsp + 1104]
    mov esi, 64
    lea rdx, [rsp + 1168]       ; K'[32] || r'[32]
    call sha3_512

    ; 3. K_bar = J(z || ct) = SHAKE256(dk[2368..2399] || ct[0..1087], 32)
    mov qword [rsp + 0], 136    ; rate = 136
    mov qword [rsp + 8], 0x1F   ; dom = 0x1F
    mov rdi, [rsp + 1264]
    add rdi, 2368               ; z (32B)
    mov esi, 32
    mov rdx, [rsp + 1272]       ; ct (1088B)
    mov ecx, 1088
    lea r8,  [rsp + 1232]       ; K_bar (32B)
    mov r9d, 32
    call keccak_2part

    ; 4. ct' = K-PKE.Encrypt(ek = dk[1152..2335], m', r')
    mov rdi, [rsp + 1264]
    add rdi, 1152               ; ek
    lea rsi, [rsp + 1104]       ; m'
    lea rdx, [rsp + 1200]       ; r'
    lea rcx, [rsp + 16]         ; ct'
    call kpke_encrypt

    ; 5. Constant-time compare ct[0..1087] vs ct'[0..1087] (136 qwords = 1088 bytes)
    mov rsi, [rsp + 1272]       ; ct
    lea rdi, [rsp + 16]         ; ct'
    xor rax, rax                ; diff accumulator
    xor ecx, ecx
.cmp_lp:
    mov rdx, [rsi + rcx*8]
    xor rdx, [rdi + rcx*8]
    or  rax, rdx
    inc ecx
    cmp ecx, 136
    jb .cmp_lp

    ; Constant-time mask: 0 if ct == ct', -1 if ct != ct'
    neg rax                     ; CF = 1 iff rax != 0
    sbb rax, rax                ; rax = 0 (equal) or -1 (mismatch)

    ; ss[i] = K'[i] ^ (mask & (K'[i] ^ K_bar[i]))
    mov rdi, [rsp + 1280]       ; ss32_out
    xor ecx, ecx
.sel_lp:
    mov r8, [rsp + 1168 + rcx*8] ; K'[i]
    mov r9, [rsp + 1232 + rcx*8] ; K_bar[i]
    xor r9, r8
    and r9, rax
    xor r8, r9
    mov [rdi + rcx*8], r8
    inc ecx
    cmp ecx, 4
    jb .sel_lp

    ; Wipe sensitive stack buffers
    lea rdi, [rsp + 16]
    mov esi, 1248
    call mem_zero

    add rsp, 1288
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
