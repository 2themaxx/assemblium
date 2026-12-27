; src/net/http.asm - Pure x86-64 Assembly HTTP/1.1 + HTTP/2 + HTTPS(TLS 1.3) + file:// client
; Supports GET/POST, redirects (301/302/303/307/308), chunked transfer-encoding,
; gzip/deflate decompression, ALPN HTTP/2 multiplexing, and dynamic mmap growth up to 4 MB.

%include "syscall.inc"
%include "abi.inc"

extern sys_openat, sys_close, sys_fstat, sys_read, sys_read_full, sys_write_all
extern sys_socket, sys_connect, sys_setsockopt, sys_now_us
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern url_parse, url_resolve
extern str_casecmp, str_eq_ci, str_find_substr, str_find_substr_ci
extern u64_to_dec, dec_to_i64, hex_to_u64
extern dns_resolve
extern inflate_gzip, inflate_zlib, inflate_raw
extern tls_connect, tls_write, tls_read, tls_close
extern h2_init_conn, h2_close_conn, h2_fetch_multi

section .rodata
str_get:        db "GET "
str_post:       db "POST "
str_http11:     db " HTTP/1.1", 13, 10, "Host: "
str_http11_len  equ $ - str_http11
str_std_hdrs:
    db 13, 10
    db "User-Agent: Assemblium/0.1 (Linux x86_64; Pure ASM)", 13, 10
    db "Accept: text/html,image/png,*/*;q=0.8", 13, 10
    db "Accept-Encoding: gzip", 13, 10
    db "Accept-Language: en-US,en;q=0.9", 13, 10
    db "Connection: keep-alive", 13, 10
str_std_hdrs_len equ $ - str_std_hdrs
str_post_hdrs:
    db "Content-Type: application/x-www-form-urlencoded", 13, 10
    db "Content-Length: "
str_post_hdrs_len equ $ - str_post_hdrs
str_crlf:       db 13, 10
str_crlf2:      db 13, 10, 13, 10
str_lf2:        db 10, 10
str_http10:     db "HTTP/1.0"

hdr_location:   db "Location"
hdr_ctype:      db "Content-Type"
hdr_clen:       db "Content-Length"
hdr_te:         db "Transfer-Encoding"
hdr_ce:         db "Content-Encoding"
hdr_conn:       db "Connection"
tok_chunked:    db "chunked"
tok_gzip:       db "gzip"
tok_deflate:    db "deflate"
tok_close:      db "close"
tok_keepalive:  db "keep-alive"

ext_png:        db ".png"
ctype_png:      db "image/png"
ctype_html:     db "text/html"

%define HTTP_INIT_CAP   (256 * 1024)
%define HTTP_MAX_CAP    (4 * 1024 * 1024)
%define HTTP_MAX_REDIR  8

%define HFL_REUSED          0x01
%define HFL_RETRY_DONE      0x02
%define HFL_HDRS_PARSED     0x04
%define HFL_BODY_COMPLETE   0x08
%define HFL_CONN_CLOSE      0x10
%define HFL_EXTRA_BYTES     0x20

section .bss
align 8
g_ka_active:    resd 1          ; 0 or 1
g_ka_scheme:    resd 1          ; SCHEME_HTTP or SCHEME_HTTPS
g_ka_port:      resd 1          ; host byte order port
g_ka_fd:        resd 1          ; TCP socket fd
g_ka_host_len:  resd 1          ; host length
g_ka_pad:       resd 1
g_ka_host:      resb HOST_MAX_LEN
align 8
g_ka_tls:       resb TLS_SIZE   ; live handshaked TlsConn (including TLS_IO_BUF)
align 8
g_ka_h2:        resb H2CONN_SIZE ; live HTTP/2 connection bound to g_ka_tls

section .text

global http_fetch, http_response_free, http_fetch_batch_same_origin

; ----------------------------------------------------------------------------
; http_response_free(rdi=resp_ptr)
; Frees mmap'd response body if present and zeroes body fields.
; ----------------------------------------------------------------------------
http_response_free:
    test rdi, rdi
    jz .done
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + RESP_BODY_PTR]
    mov rsi, [rbx + RESP_BODY_CAP]
    test rdi, rdi
    jz .clear
    test rsi, rsi
    jz .clear
    call mem_free_pages
.clear:
    mov qword [rbx + RESP_BODY_PTR], 0
    mov qword [rbx + RESP_BODY_LEN], 0
    mov qword [rbx + RESP_BODY_CAP], 0
    pop rbx
.done:
    ret

; ----------------------------------------------------------------------------
; Internal helper: buf_append(rdi=dst, rsi=pos, rdx=src, rcx=len, r8=cap) -> rax=new_pos
; ----------------------------------------------------------------------------
buf_append:
    mov r9, r8
    sub r9, rsi
    cmp rcx, r9
    cmova rcx, r9
    test rcx, rcx
    jz .ret_pos
    push rsi
    push rcx
    add rdi, rsi
    mov rsi, rdx
    mov rdx, rcx
    call mem_copy
    pop rcx
    pop rsi
    add rsi, rcx
.ret_pos:
    mov rax, rsi
    ret

; ----------------------------------------------------------------------------
; Internal helper: http_send_all(rdi=fd, rsi=tls_or_null, rdx=buf, rcx=len) -> rax (0 ok, -1 err)
; ----------------------------------------------------------------------------
http_send_all:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; fd
    mov r12, rsi                ; tls_ptr (0 if plain TCP)
    mov r13, rdx                ; buf
    mov r14, rcx                ; remaining
    test r12, r12
    jnz .tls_loop
    ; Plain TCP
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call sys_write_all
    test rax, rax
    js .err
    xor eax, eax
    jmp .ret
.tls_loop:
    test r14, r14
    jz .ok
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    call tls_write
    test rax, rax
    jle .err
    add r13, rax
    sub r14, rax
    jmp .tls_loop
.ok:
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal helper: ka_close_cached()
; Closes and clears any cached idle keep-alive connection in g_ka_*.
; ----------------------------------------------------------------------------
ka_close_cached:
    cmp dword [rel g_ka_active], 0
    je .done_fast
    sub rsp, 8
    mov dword [rel g_ka_active], 0
    cmp dword [rel g_ka_h2 + H2CONN_ACTIVE], 0
    je .chk_tls
    lea rdi, [rel g_ka_h2]
    call h2_close_conn
.chk_tls:
    cmp dword [rel g_ka_scheme], SCHEME_HTTPS
    jne .close_fd
    lea rdi, [rel g_ka_tls]
    call tls_close
.close_fd:
    mov edi, [rel g_ka_fd]
    mov dword [rel g_ka_fd], -1
    test edi, edi
    js .done
    call sys_close
.done:
    add rsp, 8
.done_fast:
    ret

; ----------------------------------------------------------------------------
; Internal helper: chunked_is_complete(rdi=body_ptr, rsi=body_len) -> rax
; Returns total consumed chunked bytes (> 0) once terminating 0-chunk and final
; CRLF (after optional trailers) have arrived, or 0 if incomplete.
; ----------------------------------------------------------------------------
chunked_is_complete:
    mov r8, rdi                 ; p = body_ptr
    lea r9, [rdi + rsi]         ; end = body_ptr + body_len

.chunk_loop:
    cmp r8, r9
    jae .incomplete

    ; Find '\n' terminating chunk-size line
    mov r10, r8
.find_lf:
    cmp r10, r9
    jae .incomplete
    cmp byte [r10], 10
    je .got_lf
    inc r10
    jmp .find_lf

.got_lf:
    ; Parse hex chunk size in [r8 .. r10)
    mov rdx, r8
.skip_ws:
    cmp rdx, r10
    jae .incomplete
    movzx eax, byte [rdx]
    cmp al, ' '
    je .ws_next
    cmp al, 9
    je .ws_next
    jmp .parse_hex
.ws_next:
    inc rdx
    jmp .skip_ws

.parse_hex:
    xor ecx, ecx                ; chunk_size
    xor r11d, r11d              ; hex digit count
.hex_loop:
    cmp rdx, r10
    jae .hex_done
    movzx eax, byte [rdx]
    cmp al, '0'
    jb .hex_done
    cmp al, '9'
    jbe .hex_dig
    cmp al, 'a'
    jb .hex_upper
    cmp al, 'f'
    ja .hex_done
    sub eax, 'a' - 10
    jmp .hex_acc
.hex_upper:
    cmp al, 'A'
    jb .hex_done
    cmp al, 'F'
    ja .hex_done
    sub eax, 'A' - 10
    jmp .hex_acc
.hex_dig:
    sub eax, '0'
.hex_acc:
    shl rcx, 4
    or rcx, rax
    cmp rcx, HTTP_MAX_CAP
    ja .incomplete
    inc r11d
    inc rdx
    jmp .hex_loop

.hex_done:
    test r11d, r11d
    jz .incomplete

    ; Advance past '\n'
    lea r8, [r10 + 1]

    ; Zero-size chunk -> expect optional trailers followed by empty line
    test rcx, rcx
    jz .trailer_loop

    ; Non-zero chunk: need chunk_size bytes + trailing \r\n (or \n)
    mov rax, r9
    sub rax, r8
    cmp rax, rcx
    jbe .incomplete
    add r8, rcx
    cmp byte [r8], 13
    jne .chk_lf
    inc r8
    cmp r8, r9
    jae .incomplete
    cmp byte [r8], 10
    jne .incomplete
    inc r8
    jmp .chunk_loop
.chk_lf:
    cmp byte [r8], 10
    jne .incomplete
    inc r8
    jmp .chunk_loop

.trailer_loop:
    cmp r8, r9
    jae .incomplete
    movzx eax, byte [r8]
    cmp al, 10
    je .done_lf
    cmp al, 13
    je .chk_done_crlf
    ; Skip trailer header line through its '\n'
.tr_scan:
    inc r8
    cmp r8, r9
    jae .incomplete
    cmp byte [r8], 10
    jne .tr_scan
    inc r8
    jmp .trailer_loop

.chk_done_crlf:
    lea rax, [r8 + 1]
    cmp rax, r9
    jae .incomplete
    cmp byte [rax], 10
    jne .incomplete
    lea r8, [rax + 1]
    jmp .complete

.done_lf:
    inc r8
.complete:
    mov rax, r8
    sub rax, rdi
    ret

.incomplete:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; http_fetch(rdi=url_str, rsi=url_len, rdx=method, rcx=post_body, r8=post_len, r9=out_resp_ptr) -> rax
; Returns 0 on success, -1 on error.
; ----------------------------------------------------------------------------
; Stack frame layout (rbp-relative; rbx..r15 saved at [rbp-8..rbp-40]):
%define H_START_US      48      ; qword: start timestamp
%define H_METHOD        56      ; qword: HTTP_GET / HTTP_POST
%define H_POST_BODY     64      ; qword
%define H_POST_LEN      72      ; qword
%define H_RESP          80      ; qword: out_resp_ptr
%define H_CUR_URL_LEN   88      ; qword
%define H_REDIR_CNT     96      ; dword
%define H_FD            100     ; dword
%define H_USED_TLS      104     ; dword
%define H_IPV4          108     ; dword
%define H_STATUS        112     ; dword
%define H_IS_CHUNKED    116     ; dword
%define H_CONTENT_ENC   120     ; dword: 0=none, 1=gzip, 2=deflate
%define H_HAS_CLEN      124     ; dword
%define H_FLAGS         128     ; dword: HFL_* bitmask (fits in disp8 -128!)
%define H_CLEN          136     ; qword
%define H_LOC_OFF       144     ; qword: offset into H_BUF_PTR
%define H_LOC_LEN       152     ; qword
%define H_BUF_PTR       160     ; qword: mmap response buffer
%define H_BUF_CAP       168     ; qword
%define H_BUF_LEN       176     ; qword
%define H_HDR_END       184     ; qword
%define H_BODY_OFF      192     ; qword
%define H_DEC_LEN       200     ; qword
%define H_TMP_NUM       208     ; qword
%define H_WIRE_LEN      216     ; qword: compressed body bytes before inflate
%define H_DNS_US        220     ; dword: DNS resolve microseconds
%define H_TLS_US        224     ; dword: TLS+X.509 handshake microseconds
%define H_CERT_OK       228     ; dword: X.509 verified flag
%define H_DNS_T0        240     ; qword: DNS timer start
%define H_H2REQ         288     ; 48 bytes (H2REQ_SIZE)
%define H_SOCKADDR      304     ; 16 bytes
%define H_NUM_STR       336     ; 32 bytes
%define H_TLS           784     ; 448 bytes (TLS_SIZE)
%define H_URL_STRUCT    1872    ; 1088 bytes (URL_SIZE)
%define H_CUR_URL       2896    ; 1024 bytes (URL_MAX_LEN)
%define H_NEXT_URL      3920    ; 1024 bytes (URL_MAX_LEN)
%define H_REQ_BUF       5968    ; 2048 bytes (also used for stat_buf in file://)
%define H_FRAME         5928    ; 40 + 5928 = 5968 (divisible by 16)

http_fetch:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, H_FRAME

    ; Save arguments
    mov r12, rdi                ; url_str
    mov r13, rsi                ; url_len
    mov [rbp - H_METHOD], rdx
    mov [rbp - H_POST_BODY], rcx
    mov [rbp - H_POST_LEN], r8
    mov [rbp - H_RESP], r9
    mov dword [rbp - H_REDIR_CNT], 0
    mov dword [rbp - H_FD], -1
    mov dword [rbp - H_USED_TLS], 0
    mov dword [rbp - H_DNS_US], 0
    mov dword [rbp - H_TLS_US], 0
    mov dword [rbp - H_CERT_OK], 0
    mov qword [rbp - H_WIRE_LEN], 0
    mov qword [rbp - H_BUF_PTR], 0
    mov qword [rbp - H_BUF_CAP], 0

    test r12, r12
    jz .fail
    test r13, r13
    jz .fail
    test r9, r9
    jz .fail

    ; Zero caller's HttpResponse struct
    mov rdi, r9
    mov esi, RESP_SIZE
    call mem_zero

    ; Record start timestamp
    call sys_now_us
    mov [rbp - H_START_US], rax

    ; Copy initial URL into H_CUR_URL
    cmp r13, URL_MAX_LEN - 1
    jb .u_ok
    mov r13, URL_MAX_LEN - 1
.u_ok:
    lea rdi, [rbp - H_CUR_URL]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    lea rdi, [rbp - H_CUR_URL]
    mov byte [rdi + r13], 0
    mov [rbp - H_CUR_URL_LEN], r13

; ============================================================================
; Main fetch / redirect loop
; ============================================================================
.fetch_loop:
    mov dword [rbp - H_FD], -1
    mov dword [rbp - H_USED_TLS], 0
    mov qword [rbp - H_BUF_PTR], 0
    mov qword [rbp - H_BUF_CAP], 0

    ; Parse current URL
    lea rdi, [rbp - H_CUR_URL]
    mov rsi, [rbp - H_CUR_URL_LEN]
    lea rdx, [rbp - H_URL_STRUCT]
    call url_parse
    test rax, rax
    js .fail

    lea rbx, [rbp - H_URL_STRUCT]
    mov eax, [rbx + URL_SCHEME]
    cmp eax, SCHEME_FILE
    je .handle_file
    cmp eax, SCHEME_HTTP
    je .handle_net
    cmp eax, SCHEME_HTTPS
    je .handle_net
    jmp .fail

; ----------------------------------------------------------------------------
; file:// handler
; ----------------------------------------------------------------------------
.handle_file:
    mov edi, AT_FDCWD
    lea rsi, [rbx + URL_PATH]
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .fail
    mov r12d, eax               ; file fd

    ; fstat for file size
    mov edi, r12d
    lea rsi, [rbp - H_REQ_BUF]  ; reuse as stat buf (144 bytes)
    call sys_fstat
    test rax, rax
    js .file_close_fail
    mov r13, [rbp - H_REQ_BUF + STAT_ST_SIZE]
    test r13, r13
    js .file_close_fail
    cmp r13, HTTP_MAX_CAP
    ja .file_close_fail

    ; Allocate page-aligned buffer with room for NUL byte
    lea r14, [r13 + 1]
    add r14, 4095
    and r14, ~4095
    mov rdi, r14
    call mem_alloc_pages
    test rax, rax
    jz .file_close_fail
    mov r15, rax                ; buf ptr

    test r13, r13
    jz .file_read_done
    mov edi, r12d
    mov rsi, r15
    mov rdx, r13
    call sys_read_full
    test rax, rax
    js .file_free_fail
    mov r13, rax
.file_read_done:
    mov edi, r12d
    call sys_close
    mov byte [r15 + r13], 0

    ; Fill HttpResponse
    mov r12, [rbp - H_RESP]
    mov dword [r12 + RESP_STATUS], 200
    mov dword [r12 + RESP_USED_TLS], 0
    mov dword [r12 + RESP_USED_H2], 0
    mov dword [r12 + RESP_CERT_VERIFIED], 0
    mov dword [r12 + RESP_DNS_US], 0
    mov dword [r12 + RESP_TLS_US], 0
    mov [r12 + RESP_RAW_WIRE_LEN], r13
    mov [r12 + RESP_BODY_PTR], r15
    mov [r12 + RESP_BODY_LEN], r13
    mov [r12 + RESP_BODY_CAP], r14

    ; Copy final URL
    mov rcx, [rbp - H_CUR_URL_LEN]
    lea rdi, [r12 + RESP_FINAL_URL]
    lea rsi, [rbp - H_CUR_URL]
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    mov byte [r12 + RESP_FINAL_URL + rcx], 0
    mov [r12 + RESP_FINAL_URL_LEN], ecx

    ; Infer Content-Type (.png -> image/png, else text/html)
    mov eax, [rbx + URL_PATH_LEN]
    cmp eax, 4
    jb .file_html
    lea rdi, [rbx + URL_PATH]
    add rdi, rax
    sub rdi, 4
    lea rsi, [rel ext_png]
    mov edx, 4
    call str_casecmp
    test rax, rax
    jnz .file_html
    lea rdi, [r12 + RESP_CTYPE]
    lea rsi, [rel ctype_png]
    mov edx, 9
    call mem_copy
    mov byte [r12 + RESP_CTYPE + 9], 0
    mov dword [r12 + RESP_CTYPE_LEN], 9
    jmp .file_done
.file_html:
    lea rdi, [r12 + RESP_CTYPE]
    lea rsi, [rel ctype_html]
    mov edx, 9
    call mem_copy
    mov byte [r12 + RESP_CTYPE + 9], 0
    mov dword [r12 + RESP_CTYPE_LEN], 9
.file_done:
    call sys_now_us
    sub rax, [rbp - H_START_US]
    mov [r12 + RESP_ELAPSED_US], rax
    xor eax, eax
    jmp .ret

.file_free_fail:
    mov rdi, r15
    mov rsi, r14
    call mem_free_pages
.file_close_fail:
    mov edi, r12d
    call sys_close
    jmp .fail

; ----------------------------------------------------------------------------
; http:// and https:// handler
; ----------------------------------------------------------------------------
.handle_net:
    mov dword [rbp - H_FLAGS], 0

.connect_try:
    lea rbx, [rbp - H_URL_STRUCT]
    mov dword [rbp - H_FD], -1
    mov dword [rbp - H_USED_TLS], 0
    mov dword [rbp - H_TLS_US], 0
    mov dword [rbp - H_CERT_OK], 0
    and byte [rbp - H_FLAGS], HFL_RETRY_DONE

    ; 0. Try reusing same-origin keep-alive connection (HTTP/2 or HTTP/1.1) from g_ka_*
    test byte [rbp - H_FLAGS], HFL_RETRY_DONE
    jnz .ka_miss
    cmp dword [rel g_ka_active], 0
    je .ka_miss
    mov eax, [rbx + URL_SCHEME]
    cmp eax, [rel g_ka_scheme]
    jne .ka_miss
    mov eax, [rbx + URL_PORT]
    cmp eax, [rel g_ka_port]
    jne .ka_miss
    lea rdi, [rel g_ka_host]
    mov esi, [rel g_ka_host_len]
    lea rdx, [rbx + URL_HOST]
    mov ecx, [rbx + URL_HOST_LEN]
    call str_eq_ci
    test rax, rax
    jz .ka_miss

    ; Same-origin keep-alive HIT!
    ; If active HTTP/2 connection, keep it in g_ka_tls + g_ka_h2 and run H2 directly!
    cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    jne .ka_h1_take
    cmp dword [rel g_ka_h2 + H2CONN_ACTIVE], 1
    jne .ka_h1_take
    or byte [rbp - H_FLAGS], HFL_REUSED
    mov dword [rbp - H_USED_TLS], 1
    mov eax, [rel g_ka_tls + TLS_CERT_VERIFIED]
    mov [rbp - H_CERT_OK], eax
    mov eax, [rel g_ka_tls + TLS_HS_US]
    mov [rbp - H_TLS_US], eax
    jmp .do_h2_fetch

.ka_h1_take:
    ; HTTP/1.1 keep-alive HIT: take ownership & skip DNS + TCP + TLS!
    mov dword [rel g_ka_active], 0
    mov eax, [rel g_ka_fd]
    mov [rbp - H_FD], eax
    mov dword [rel g_ka_fd], -1
    or byte [rbp - H_FLAGS], HFL_REUSED
    cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    jne .build_req
    lea rdi, [rbp - H_TLS]
    lea rsi, [rel g_ka_tls]
    mov edx, TLS_SIZE
    call mem_copy
    mov qword [rel g_ka_tls + TLS_IO_BUF], 0
    mov dword [rbp - H_USED_TLS], 1
    mov eax, [rbp - H_TLS + TLS_CERT_VERIFIED]
    mov [rbp - H_CERT_OK], eax
    mov eax, [rbp - H_TLS + TLS_HS_US]
    mov [rbp - H_TLS_US], eax
    jmp .build_req

.ka_miss:
    ; Close any idle keep-alive connection to a different origin to avoid leaks
    call ka_close_cached

    ; 1. Resolve host via DNS (timed for RESP_DNS_US)
    call sys_now_us
    mov [rbp - H_DNS_T0], rax
    lea rdi, [rbx + URL_HOST]
    mov esi, [rbx + URL_HOST_LEN]
    lea rdx, [rbp - H_IPV4]
    call dns_resolve
    test rax, rax
    js .fail
    call sys_now_us
    sub rax, [rbp - H_DNS_T0]
    add [rbp - H_DNS_US], eax

    ; 2. Open TCP socket, enable TCP_NODELAY, & connect
    mov edi, AF_INET
    mov esi, SOCK_STREAM
    xor edx, edx
    call sys_socket
    test rax, rax
    js .fail
    mov [rbp - H_FD], eax

    mov dword [rbp - H_TMP_NUM], 1
    mov edi, eax
    mov esi, IPPROTO_TCP
    mov edx, TCP_NODELAY
    lea rcx, [rbp - H_TMP_NUM]
    mov r8d, 4
    call sys_setsockopt

    lea rdi, [rbp - H_SOCKADDR]
    mov word [rdi + 0], AF_INET
    mov eax, [rbx + URL_PORT]
    rol ax, 8                   ; htons(port)
    mov [rdi + 2], ax
    mov eax, [rbp - H_IPV4]
    mov [rdi + 4], eax
    mov qword [rdi + 8], 0

    mov edi, [rbp - H_FD]
    lea rsi, [rbp - H_SOCKADDR]
    mov edx, 16
    call sys_connect
    test rax, rax
    js .cleanup_fail

    ; 3. If HTTPS, perform TLS 1.3 handshake
    cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    jne .build_req
    lea rdi, [rbp - H_TLS]
    mov esi, TLS_SIZE
    call mem_zero
    lea rdi, [rbp - H_TLS]
    mov esi, [rbp - H_FD]
    lea rdx, [rbx + URL_HOST]
    mov ecx, [rbx + URL_HOST_LEN]
    call tls_connect
    test rax, rax
    js .cleanup_fail
    mov dword [rbp - H_USED_TLS], 1
    mov eax, [rbp - H_TLS + TLS_CERT_VERIFIED]
    mov [rbp - H_CERT_OK], eax
    mov eax, [rbp - H_TLS + TLS_HS_US]
    mov [rbp - H_TLS_US], eax

    ; Check ALPN: if h2 (1), initialize HTTP/2 in g_ka_* and dispatch!
    cmp dword [rbp - H_TLS + TLS_ALPN_PROTO], 1
    jne .build_req

    ; Move live TLS connection + fd into g_ka_* so g_ka_h2 binds permanently to &g_ka_tls
    mov eax, [rbx + URL_SCHEME]
    mov [rel g_ka_scheme], eax
    mov eax, [rbx + URL_PORT]
    mov [rel g_ka_port], eax
    mov eax, [rbp - H_FD]
    mov [rel g_ka_fd], eax
    mov dword [rbp - H_FD], -1
    mov ecx, [rbx + URL_HOST_LEN]
    mov [rel g_ka_host_len], ecx
    lea rdi, [rel g_ka_host]
    lea rsi, [rbx + URL_HOST]
    mov edx, ecx
    call mem_copy
    lea rdi, [rel g_ka_tls]
    lea rsi, [rbp - H_TLS]
    mov edx, TLS_SIZE
    call mem_copy
    mov qword [rbp - H_TLS + TLS_IO_BUF], 0
    mov dword [rel g_ka_active], 1

    lea rdi, [rel g_ka_h2]
    lea rsi, [rel g_ka_tls]
    call h2_init_conn
    test rax, rax
    jns .do_h2_fetch
    call ka_close_cached
    jmp .fail

; ----------------------------------------------------------------------------
; HTTP/2 single-request execution (with redirect & stale-connection retry)
; ----------------------------------------------------------------------------
.do_h2_fetch:
    lea rbx, [rbp - H_URL_STRUCT]
    lea r12, [rbp - H_H2REQ]
    lea rax, [rbx + URL_PATH]
    mov [r12 + H2REQ_PATH_PTR], rax
    mov eax, [rbx + URL_PATH_LEN]
    mov [r12 + H2REQ_PATH_LEN], eax
    mov eax, [rbp - H_METHOD]
    mov [r12 + H2REQ_METHOD], eax
    mov rax, [rbp - H_POST_BODY]
    mov [r12 + H2REQ_BODY_PTR], rax
    mov rax, [rbp - H_POST_LEN]
    mov [r12 + H2REQ_BODY_LEN], rax
    mov rax, [rbp - H_RESP]
    mov [r12 + H2REQ_RESP_PTR], rax
    mov dword [r12 + H2REQ_STREAM_ID], 0
    mov dword [r12 + H2REQ_DONE], 0

    lea rdi, [rel g_ka_h2]
    lea rsi, [rbx + URL_HOST]
    mov edx, [rbx + URL_HOST_LEN]
    mov rcx, r12
    mov r8d, 1
    call h2_fetch_multi
    mov r13, rax

    ; If peer sent GOAWAY or connection failed, evict dead H2 cache entry
    cmp dword [rel g_ka_h2 + H2CONN_ACTIVE], 0
    jne .h2_chk_rc
    call ka_close_cached

.h2_chk_rc:
    test r13, r13
    jns .h2_chk_redir
    ; Retry once if we reused a stale cached HTTP/2 connection
    mov al, [rbp - H_FLAGS]
    and al, (HFL_REUSED | HFL_RETRY_DONE)
    cmp al, HFL_REUSED
    jne .h2_fail
    call ka_close_cached
    mov dword [rbp - H_FLAGS], HFL_RETRY_DONE
    jmp .connect_try
.h2_fail:
    call ka_close_cached
    jmp .fail

.h2_chk_redir:
    mov r15, [rbp - H_RESP]
    mov eax, [r15 + RESP_STATUS]
    cmp eax, 301
    je .h2_is_redir
    cmp eax, 302
    je .h2_is_redir
    cmp eax, 303
    je .h2_is_redir
    cmp eax, 307
    je .h2_is_redir
    cmp eax, 308
    jne .h2_finish
.h2_is_redir:
    cmp dword [r15 + RESP_FINAL_URL_LEN], 0
    je .h2_finish
    cmp dword [rbp - H_REDIR_CNT], HTTP_MAX_REDIR
    jae .h2_finish

    ; Resolve Location (stored by h2_fetch_multi in RESP_FINAL_URL)
    lea rdi, [rbp - H_URL_STRUCT]
    lea rsi, [r15 + RESP_FINAL_URL]
    mov edx, [r15 + RESP_FINAL_URL_LEN]
    lea rcx, [rbp - H_NEXT_URL]
    mov r8d, URL_MAX_LEN
    call url_resolve
    mov r14, rax

    lea rdi, [rbp - H_CUR_URL]
    lea rsi, [rbp - H_NEXT_URL]
    mov rdx, r14
    call mem_copy
    lea rdi, [rbp - H_CUR_URL]
    mov byte [rdi + r14], 0
    mov [rbp - H_CUR_URL_LEN], r14

    ; Switch POST -> GET for 301/302/303
    mov eax, [r15 + RESP_STATUS]
    cmp eax, 303
    ja .h2_redir_go
    mov qword [rbp - H_METHOD], HTTP_GET
    mov qword [rbp - H_POST_BODY], 0
    mov qword [rbp - H_POST_LEN], 0
.h2_redir_go:
    mov rdi, r15
    call http_response_free
    inc dword [rbp - H_REDIR_CNT]
    jmp .fetch_loop

.h2_finish:
    ; Populate DNS timing, final URL, and total elapsed microseconds
    mov eax, [rbp - H_DNS_US]
    mov [r15 + RESP_DNS_US], eax
    mov rcx, [rbp - H_CUR_URL_LEN]
    lea rdi, [r15 + RESP_FINAL_URL]
    lea rsi, [rbp - H_CUR_URL]
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    mov byte [r15 + RESP_FINAL_URL + rcx], 0
    mov [r15 + RESP_FINAL_URL_LEN], ecx
    call sys_now_us
    sub rax, [rbp - H_START_US]
    mov [r15 + RESP_ELAPSED_US], rax
    xor eax, eax
    jmp .ret

.build_req:
    ; 4. Build HTTP/1.1 request headers into H_REQ_BUF
    lea r12, [rbp - H_REQ_BUF]  ; dst
    xor r13, r13                ; pos
    mov r14d, 2048              ; cap

    ; Method ("GET " or "POST ")
    cmp qword [rbp - H_METHOD], HTTP_POST
    je .m_post
    lea rdx, [rel str_get]
    mov ecx, 4
    jmp .m_emit
.m_post:
    lea rdx, [rel str_post]
    mov ecx, 5
.m_emit:
    mov rdi, r12
    mov rsi, r13
    mov r8, r14
    call buf_append
    mov r13, rax

    ; Path
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rbx + URL_PATH]
    mov ecx, [rbx + URL_PATH_LEN]
    mov r8, r14
    call buf_append
    mov r13, rax

    ; " HTTP/1.1\r\nHost: "
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_http11]
    mov ecx, str_http11_len
    mov r8, r14
    call buf_append
    mov r13, rax

    ; Host
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rbx + URL_HOST]
    mov ecx, [rbx + URL_HOST_LEN]
    mov r8, r14
    call buf_append
    mov r13, rax

    ; Optional :port if non-default
    mov eax, [rbx + URL_PORT]
    cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    jne .chk_p80
    cmp eax, 443
    je .std_hdrs
    jmp .emit_port
.chk_p80:
    cmp eax, 80
    je .std_hdrs
.emit_port:
    cmp r13, r14
    jae .std_hdrs
    mov byte [r12 + r13], ':'
    inc r13
    mov edi, eax
    lea rsi, [rbp - H_NUM_STR]
    call u64_to_dec
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rbp - H_NUM_STR]
    mov rcx, rax
    mov r8, r14
    call buf_append
    mov r13, rax

.std_hdrs:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_std_hdrs]
    mov ecx, str_std_hdrs_len
    mov r8, r14
    call buf_append
    mov r13, rax

    ; POST headers if HTTP_POST
    cmp qword [rbp - H_METHOD], HTTP_POST
    jne .end_hdrs
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_post_hdrs]
    mov ecx, str_post_hdrs_len
    mov r8, r14
    call buf_append
    mov r13, rax

    mov rdi, [rbp - H_POST_LEN]
    lea rsi, [rbp - H_NUM_STR]
    call u64_to_dec
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rbp - H_NUM_STR]
    mov rcx, rax
    mov r8, r14
    call buf_append
    mov r13, rax

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_crlf]
    mov ecx, 2
    mov r8, r14
    call buf_append
    mov r13, rax

.end_hdrs:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_crlf]
    mov ecx, 2
    mov r8, r14
    call buf_append
    mov r13, rax

    ; 5. Send request headers (+ POST body if any)
    mov edi, [rbp - H_FD]
    xor esi, esi
    cmp dword [rbp - H_USED_TLS], 0
    je .send_hdrs
    lea rsi, [rbp - H_TLS]
.send_hdrs:
    mov rdx, r12
    mov rcx, r13
    call http_send_all
    test rax, rax
    js .maybe_stale_retry

.send_post_chk:
    cmp qword [rbp - H_METHOD], HTTP_POST
    jne .recv_init
    mov rcx, [rbp - H_POST_LEN]
    test rcx, rcx
    jz .recv_init
    mov rdx, [rbp - H_POST_BODY]
    test rdx, rdx
    jz .recv_init
    mov edi, [rbp - H_FD]
    xor esi, esi
    cmp dword [rbp - H_USED_TLS], 0
    je .send_post
    lea rsi, [rbp - H_TLS]
.send_post:
    call http_send_all
    test rax, rax
    js .maybe_stale_retry

    ; 6. Read HTTP response with incremental keep-alive framing
.recv_init:
    mov edi, HTTP_INIT_CAP
    call mem_alloc_pages
    test rax, rax
    jz .cleanup_fail
    mov [rbp - H_BUF_PTR], rax
    mov qword [rbp - H_BUF_CAP], HTTP_INIT_CAP
    mov qword [rbp - H_BUF_LEN], 0
    and byte [rbp - H_FLAGS], (HFL_REUSED | HFL_RETRY_DONE)
    mov dword [rbp - H_IS_CHUNKED], 0
    mov dword [rbp - H_CONTENT_ENC], 0
    mov dword [rbp - H_HAS_CLEN], 0
    mov qword [rbp - H_CLEN], 0
    mov qword [rbp - H_LOC_OFF], 0
    mov qword [rbp - H_LOC_LEN], 0
    ; Clear RESP_CTYPE in case of previous redirect
    mov rax, [rbp - H_RESP]
    mov dword [rax + RESP_CTYPE_LEN], 0
    mov byte [rax + RESP_CTYPE], 0

.recv_loop:
    mov r12, [rbp - H_BUF_PTR]
    mov r13, [rbp - H_BUF_CAP]
    mov r14, [rbp - H_BUF_LEN]

    ; Grow buffer if < 16 KB remaining and cap < 4 MB
    mov rax, r13
    sub rax, r14
    cmp rax, 16384
    jae .do_read
    cmp r13, HTTP_MAX_CAP
    jae .do_read
    lea r15, [r13 * 2]
    cmp r15, HTTP_MAX_CAP
    jbe .grow_alloc
    mov r15, HTTP_MAX_CAP
.grow_alloc:
    mov rdi, r15
    call mem_alloc_pages
    test rax, rax
    jz .do_read                 ; continue with current cap if OOM
    push rax
    mov rdi, rax
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    mov rdi, r12
    mov rsi, r13
    call mem_free_pages
    pop rax
    mov r12, rax
    mov r13, r15
    mov [rbp - H_BUF_PTR], r12
    mov [rbp - H_BUF_CAP], r13

.do_read:
    mov rdx, r13
    sub rdx, r14
    dec rdx                     ; keep 1 byte for trailing NUL
    jle .recv_done
    lea rsi, [r12 + r14]
    cmp dword [rbp - H_USED_TLS], 0
    jne .read_tls
.read_tcp:
    mov edi, [rbp - H_FD]
    call sys_read
    cmp rax, -EINTR
    je .read_tcp
    jmp .read_chk
.read_tls:
    lea rdi, [rbp - H_TLS]
    call tls_read
.read_chk:
    test rax, rax
    jg .read_add
    ; EOF or error
    test r14, r14
    jz .maybe_stale_retry
    or byte [rbp - H_FLAGS], HFL_CONN_CLOSE
    jmp .recv_done

.read_add:
    add r14, rax
    mov [rbp - H_BUF_LEN], r14

    ; If headers already parsed, check keep-alive body completion
    test byte [rbp - H_FLAGS], HFL_HDRS_PARSED
    jnz .chk_body_complete

    ; Locate header/body separator ("\r\n\r\n" or fallback "\n\n")
    mov rdi, r12
    mov rsi, r14
    lea rdx, [rel str_crlf2]
    mov ecx, 4
    call str_find_substr
    test rax, rax
    jns .found_crlf2
    mov rdi, r12
    mov rsi, r14
    lea rdx, [rel str_lf2]
    mov ecx, 2
    call str_find_substr
    test rax, rax
    js .recv_loop               ; headers incomplete, read more
    mov [rbp - H_HDR_END], rax
    add rax, 2
    mov [rbp - H_BODY_OFF], rax
    jmp .parse_status
.found_crlf2:
    mov [rbp - H_HDR_END], rax
    add rax, 4
    mov [rbp - H_BODY_OFF], rax

.parse_status:
    ; Parse HTTP version (HTTP/1.0 defaults to Connection: close) and status code
    mov r14, [rbp - H_HDR_END]
    cmp r14, 8
    jb .find_sp_init
    mov rdi, r12
    lea rsi, [rel str_http10]
    mov edx, 8
    call str_casecmp
    test rax, rax
    jnz .find_sp_init
    or byte [rbp - H_FLAGS], HFL_CONN_CLOSE
.find_sp_init:
    xor rcx, rcx
.find_sp:
    cmp rcx, r14
    jae .cleanup_fail
    movzx eax, byte [r12 + rcx]
    cmp al, 10
    je .cleanup_fail
    cmp al, ' '
    je .got_sp
    inc rcx
    jmp .find_sp
.got_sp:
    inc rcx
    lea rdi, [r12 + rcx]
    mov rsi, r14
    sub rsi, rcx
    lea rdx, [rbp - H_TMP_NUM]
    call dec_to_i64
    mov eax, [rbp - H_TMP_NUM]
    mov [rbp - H_STATUS], eax

    ; Advance past first line ('\n')
    xor r15, r15
.skip_first_line:
    cmp r15, r14
    jae .hdrs_done_parse
    cmp byte [r12 + r15], 10
    je .hdr_line_start
    inc r15
    jmp .skip_first_line
.hdr_line_start:
    inc r15

    ; Parse header lines [r15 .. r14)
.hdr_loop:
    cmp r15, r14
    jae .hdrs_done_parse
    mov r8, r15                 ; line start
.hdr_eol:
    cmp r15, r14
    jae .hdr_got_eol
    cmp byte [r12 + r15], 10
    je .hdr_got_eol
    inc r15
    jmp .hdr_eol
.hdr_got_eol:
    mov r9, r15                 ; line end
    cmp r15, r14
    jae .hdr_strip_cr
    inc r15                     ; skip '\n' for next iter
.hdr_strip_cr:
    cmp r9, r8
    jbe .hdr_loop
    cmp byte [r12 + r9 - 1], 13
    jne .hdr_find_colon
    dec r9
.hdr_find_colon:
    mov r10, r8
.colon_lp:
    cmp r10, r9
    jae .hdr_loop               ; no colon on line
    cmp byte [r12 + r10], ':'
    je .got_colon
    inc r10
    jmp .colon_lp
.got_colon:
    ; Name = [r12+r8 .. r12+r10), len = r10 - r8
    ; Val  = [r12+r10+1 .. r12+r9), trimmed
    mov r11, r10
    sub r11, r8                 ; name_len
    inc r10                     ; val start
.val_tl:
    cmp r10, r9
    jae .val_tr
    movzx eax, byte [r12 + r10]
    cmp al, ' '
    je .val_tl_inc
    cmp al, 9
    je .val_tl_inc
    jmp .val_tr
.val_tl_inc:
    inc r10
    jmp .val_tl
.val_tr:
    cmp r9, r10
    jbe .val_ready
    movzx eax, byte [r12 + r9 - 1]
    cmp al, ' '
    je .val_tr_dec
    cmp al, 9
    je .val_tr_dec
    jmp .val_ready
.val_tr_dec:
    dec r9
    jmp .val_tr
.val_ready:
    sub r9, r10                 ; r9 = val_len
    lea r10, [r12 + r10]        ; r10 = val_ptr
    lea r8, [r12 + r8]          ; r8  = name_ptr

    ; Match "Location" (8)
    cmp r11, 8
    jne .chk_ctype
    mov rdi, r8
    lea rsi, [rel hdr_location]
    mov edx, 8
    push r9
    push r10
    call str_casecmp
    pop r10
    pop r9
    test rax, rax
    jnz .hdr_loop
    mov rax, r10
    sub rax, r12                ; store offset relative to H_BUF_PTR
    mov [rbp - H_LOC_OFF], rax
    mov [rbp - H_LOC_LEN], r9
    jmp .hdr_loop

.chk_ctype:
    ; Match "Content-Type" (12)
    cmp r11, 12
    jne .chk_clen
    mov rdi, r8
    lea rsi, [rel hdr_ctype]
    mov edx, 12
    push r9
    push r10
    call str_casecmp
    pop r10
    pop r9
    test rax, rax
    jnz .hdr_loop
    ; Copy immediately into RESP_CTYPE before body overwrites headers
    mov rax, [rbp - H_RESP]
    cmp r9, CTYPE_MAX_LEN - 1
    jb .ct_len_ok
    mov r9, CTYPE_MAX_LEN - 1
.ct_len_ok:
    lea rdi, [rax + RESP_CTYPE]
    mov rsi, r10
    mov rdx, r9
    push rax
    push r9
    call mem_copy
    pop r9
    pop rax
    mov byte [rax + RESP_CTYPE + r9], 0
    mov [rax + RESP_CTYPE_LEN], r9d
    jmp .hdr_loop

.chk_clen:
    ; Match "Content-Length" (14)
    cmp r11, 14
    jne .chk_te
    mov rdi, r8
    lea rsi, [rel hdr_clen]
    mov edx, 14
    push r9
    push r10
    call str_casecmp
    pop r10
    pop r9
    test rax, rax
    jnz .hdr_loop
    mov rdi, r10
    mov rsi, r9
    lea rdx, [rbp - H_TMP_NUM]
    call dec_to_i64
    test rax, rax
    jz .hdr_loop
    mov rax, [rbp - H_TMP_NUM]
    test rax, rax
    js .hdr_loop
    mov [rbp - H_CLEN], rax
    mov dword [rbp - H_HAS_CLEN], 1
    jmp .hdr_loop

.chk_te:
    ; Match "Transfer-Encoding" (17)
    cmp r11, 17
    jne .chk_ce
    mov rdi, r8
    lea rsi, [rel hdr_te]
    mov edx, 17
    push r9
    push r10
    call str_casecmp
    pop r10
    pop r9
    test rax, rax
    jnz .hdr_loop
    mov rdi, r10
    mov rsi, r9
    lea rdx, [rel tok_chunked]
    mov ecx, 7
    call str_find_substr_ci
    test rax, rax
    js .hdr_loop
    mov dword [rbp - H_IS_CHUNKED], 1
    jmp .hdr_loop

.chk_ce:
    ; Match "Content-Encoding" (16)
    cmp r11, 16
    jne .chk_conn
    mov rdi, r8
    lea rsi, [rel hdr_ce]
    mov edx, 16
    push r9
    push r10
    call str_casecmp
    pop r10
    pop r9
    test rax, rax
    jnz .hdr_loop
    mov rdi, r10
    mov rsi, r9
    lea rdx, [rel tok_gzip]
    mov ecx, 4
    push r9
    push r10
    call str_find_substr_ci
    pop r10
    pop r9
    test rax, rax
    js .chk_deflate
    mov dword [rbp - H_CONTENT_ENC], 1
    jmp .hdr_loop
.chk_deflate:
    mov rdi, r10
    mov rsi, r9
    lea rdx, [rel tok_deflate]
    mov ecx, 7
    call str_find_substr_ci
    test rax, rax
    js .hdr_loop
    mov dword [rbp - H_CONTENT_ENC], 2
    jmp .hdr_loop

.chk_conn:
    ; Match "Connection" (10)
    cmp r11, 10
    jne .hdr_loop
    mov rdi, r8
    lea rsi, [rel hdr_conn]
    mov edx, 10
    push r9
    push r10
    call str_casecmp
    pop r10
    pop r9
    test rax, rax
    jnz .hdr_loop
    mov rdi, r10
    mov rsi, r9
    lea rdx, [rel tok_close]
    mov ecx, 5
    push r9
    push r10
    call str_find_substr_ci
    pop r10
    pop r9
    test rax, rax
    js .chk_conn_ka
    or byte [rbp - H_FLAGS], HFL_CONN_CLOSE
    jmp .hdr_loop
.chk_conn_ka:
    mov rdi, r10
    mov rsi, r9
    lea rdx, [rel tok_keepalive]
    mov ecx, 10
    call str_find_substr_ci
    test rax, rax
    js .hdr_loop
    and byte [rbp - H_FLAGS], ~HFL_CONN_CLOSE
    jmp .hdr_loop

.hdrs_done_parse:
    or byte [rbp - H_FLAGS], HFL_HDRS_PARSED
    ; 204 No Content and 304 Not Modified have empty body per RFC 9112
    cmp dword [rbp - H_IS_CHUNKED], 0
    jne .chk_body_complete
    cmp dword [rbp - H_HAS_CLEN], 0
    jne .chk_body_complete
    mov eax, [rbp - H_STATUS]
    cmp eax, 204
    je .no_body_status
    cmp eax, 304
    jne .chk_body_complete
.no_body_status:
    mov dword [rbp - H_HAS_CLEN], 1
    mov qword [rbp - H_CLEN], 0

.chk_body_complete:
    mov r12, [rbp - H_BUF_PTR]
    mov r14, [rbp - H_BUF_LEN]
    cmp dword [rbp - H_IS_CHUNKED], 0
    jne .chk_chunked_done
    cmp dword [rbp - H_HAS_CLEN], 0
    je .recv_loop               ; close-delimited: read until EOF
    mov rax, [rbp - H_BODY_OFF]
    add rax, [rbp - H_CLEN]
    cmp r14, rax
    jb .recv_loop
    ja .body_extra
    or byte [rbp - H_FLAGS], HFL_BODY_COMPLETE
    jmp .recv_done

.chk_chunked_done:
    mov rcx, [rbp - H_BODY_OFF]
    lea rdi, [r12 + rcx]
    mov r15, r14
    sub r15, rcx                ; received body_len
    mov rsi, r15
    call chunked_is_complete
    test rax, rax
    jz .recv_loop
    cmp rax, r15
    jne .body_extra
    or byte [rbp - H_FLAGS], HFL_BODY_COMPLETE
    jmp .recv_done

.body_extra:
    or byte [rbp - H_FLAGS], (HFL_BODY_COMPLETE | HFL_EXTRA_BYTES)
    jmp .recv_done

; Stale keep-alive connection retry (once per hop)
.maybe_stale_retry:
    mov al, [rbp - H_FLAGS]
    and al, (HFL_REUSED | HFL_RETRY_DONE)
    cmp al, HFL_REUSED
    jne .cleanup_fail
.stale_retry:
    cmp dword [rbp - H_USED_TLS], 0
    je .sr_sock
    cmp dword [rbp - H_FD], 0
    jl .sr_buf
    lea rdi, [rbp - H_TLS]
    call tls_close
.sr_sock:
    mov edi, [rbp - H_FD]
    test edi, edi
    js .sr_buf
    call sys_close
    mov dword [rbp - H_FD], -1
.sr_buf:
    mov rdi, [rbp - H_BUF_PTR]
    mov rsi, [rbp - H_BUF_CAP]
    test rdi, rdi
    jz .sr_go
    call mem_free_pages
    mov qword [rbp - H_BUF_PTR], 0
    mov qword [rbp - H_BUF_CAP], 0
.sr_go:
    mov dword [rbp - H_USED_TLS], 0
    mov dword [rbp - H_FLAGS], HFL_RETRY_DONE
    jmp .connect_try

.recv_done:
    ; Keep connection alive in g_ka_* iff framing completed cleanly & no Connection: close
    mov al, [rbp - H_FLAGS]
    and al, (HFL_HDRS_PARSED | HFL_BODY_COMPLETE | HFL_CONN_CLOSE | HFL_EXTRA_BYTES)
    cmp al, (HFL_HDRS_PARSED | HFL_BODY_COMPLETE)
    jne .close_conn
    cmp dword [rbp - H_FD], 0
    jl .close_conn
    cmp dword [rbp - H_USED_TLS], 0
    je .save_ka
    cmp dword [rbp - H_TLS + TLS_PT_LEN], 0
    jne .close_conn

.save_ka:
    call ka_close_cached
    lea rbx, [rbp - H_URL_STRUCT]
    mov ecx, [rbx + URL_HOST_LEN]
    cmp ecx, HOST_MAX_LEN
    ja .close_conn
    mov eax, [rbx + URL_SCHEME]
    mov [rel g_ka_scheme], eax
    mov eax, [rbx + URL_PORT]
    mov [rel g_ka_port], eax
    mov eax, [rbp - H_FD]
    mov [rel g_ka_fd], eax
    mov [rel g_ka_host_len], ecx
    lea rdi, [rel g_ka_host]
    lea rsi, [rbx + URL_HOST]
    mov edx, ecx
    call mem_copy
    cmp dword [rbp - H_USED_TLS], 0
    je .ka_mark_active
    lea rdi, [rel g_ka_tls]
    lea rsi, [rbp - H_TLS]
    mov edx, TLS_SIZE
    call mem_copy
    mov qword [rbp - H_TLS + TLS_IO_BUF], 0
.ka_mark_active:
    mov dword [rel g_ka_active], 1
    mov dword [rbp - H_FD], -1
    jmp .after_conn_finish

.close_conn:
    cmp dword [rbp - H_USED_TLS], 0
    je .close_sock_only
    lea rdi, [rbp - H_TLS]
    call tls_close
.close_sock_only:
    mov edi, [rbp - H_FD]
    test edi, edi
    js .after_conn_finish
    call sys_close
    mov dword [rbp - H_FD], -1

.after_conn_finish:
    test byte [rbp - H_FLAGS], HFL_HDRS_PARSED
    jz .cleanup_fail
    mov r12, [rbp - H_BUF_PTR]
    mov r13, [rbp - H_BUF_LEN]
    mov byte [r12 + r13], 0

.hdrs_done:
    ; 8. Check for HTTP redirect (301, 302, 303, 307, 308)
    mov eax, [rbp - H_STATUS]
    cmp eax, 301
    je .is_redir
    cmp eax, 302
    je .is_redir
    cmp eax, 303
    je .is_redir
    cmp eax, 307
    je .is_redir
    cmp eax, 308
    jne .process_body
.is_redir:
    cmp qword [rbp - H_LOC_LEN], 0
    je .process_body
    cmp dword [rbp - H_REDIR_CNT], HTTP_MAX_REDIR
    jae .process_body

    ; Resolve Location against current Url struct into H_NEXT_URL
    lea rdi, [rbp - H_URL_STRUCT]
    mov rsi, [rbp - H_BUF_PTR]
    add rsi, [rbp - H_LOC_OFF]
    mov rdx, [rbp - H_LOC_LEN]
    lea rcx, [rbp - H_NEXT_URL]
    mov r8d, URL_MAX_LEN
    call url_resolve
    mov r14, rax

    ; Copy resolved URL to H_CUR_URL
    lea rdi, [rbp - H_CUR_URL]
    lea rsi, [rbp - H_NEXT_URL]
    mov rdx, r14
    call mem_copy
    lea rdi, [rbp - H_CUR_URL]
    mov byte [rdi + r14], 0
    mov [rbp - H_CUR_URL_LEN], r14

    ; Switch POST -> GET for 301/302/303
    mov eax, [rbp - H_STATUS]
    cmp eax, 303
    ja .redir_keep_method
    mov qword [rbp - H_METHOD], HTTP_GET
    mov qword [rbp - H_POST_BODY], 0
    mov qword [rbp - H_POST_LEN], 0
.redir_keep_method:
    ; Free response buffer and follow redirect
    mov rdi, [rbp - H_BUF_PTR]
    mov rsi, [rbp - H_BUF_CAP]
    call mem_free_pages
    mov qword [rbp - H_BUF_PTR], 0
    inc dword [rbp - H_REDIR_CNT]
    jmp .fetch_loop

; ----------------------------------------------------------------------------
; 9. Decode body (chunked or plain) in-place into H_BUF_PTR
; ----------------------------------------------------------------------------
.process_body:
    mov r12, [rbp - H_BUF_PTR]  ; dst base
    mov r13, [rbp - H_BODY_OFF] ; src offset (>= 12)
    mov r14, [rbp - H_BUF_LEN]  ; total_len

    cmp dword [rbp - H_IS_CHUNKED], 0
    jne .decode_chunked

    ; Plain body: shift left from r12+r13 to r12 (safe forward copy since dst < src)
    mov r15, r14
    sub r15, r13                ; body_len
    cmp dword [rbp - H_HAS_CLEN], 0
    je .shift_plain
    mov rax, [rbp - H_CLEN]
    test rax, rax
    js .shift_plain
    cmp rax, r15
    jae .shift_plain
    mov r15, rax
.shift_plain:
    mov rdi, r12
    lea rsi, [r12 + r13]
    mov rdx, r15
    call mem_copy
    mov [rbp - H_BUF_LEN], r15
    jmp .maybe_decompress

.decode_chunked:
    ; In-place chunked decoding: dst starts at r12, src starts at r12+r13 (dst < src always)
    lea rsi, [r12 + r13]        ; src
    lea r8, [r12 + r14]         ; src_end
    mov rdi, r12                ; dst
    xor r15, r15                ; out_len
.chk_loop:
    cmp rsi, r8
    jae .chk_done
    ; Find end of chunk-size line ('\n')
    mov r9, rsi
.chk_eol:
    cmp r9, r8
    jae .chk_parse_sz
    cmp byte [r9], 10
    je .chk_parse_sz
    inc r9
    jmp .chk_eol
.chk_parse_sz:
    ; Parse hex chunk size (stops at ';', '\r', '\n', etc.)
    push rdi
    push rsi
    push r8
    push r9
    mov rdi, rsi
    mov rsi, r9
    sub rsi, rdi
    lea rdx, [rbp - H_TMP_NUM]
    call hex_to_u64
    pop r9
    pop r8
    pop rsi
    pop rdi
    test rax, rax
    jz .chk_done                ; no hex digits -> stop
    ; Advance src past '\n'
    mov rsi, r9
    cmp rsi, r8
    jae .chk_done
    inc rsi
    mov rcx, [rbp - H_TMP_NUM]  ; chunk_size
    test rcx, rcx
    jz .chk_done                ; terminating 0-size chunk
    ; Clamp chunk_size to available bytes
    mov rax, r8
    sub rax, rsi
    cmp rcx, rax
    cmova rcx, rax
    add r15, rcx
    cld
    rep movsb
    ; Skip trailing \r\n after chunk payload
    cmp rsi, r8
    jae .chk_done
    cmp byte [rsi], 13
    jne .chk_skip_lf
    inc rsi
    cmp rsi, r8
    jae .chk_done
.chk_skip_lf:
    cmp byte [rsi], 10
    jne .chk_loop
    inc rsi
    jmp .chk_loop
.chk_done:
    mov [rbp - H_BUF_LEN], r15

; ----------------------------------------------------------------------------
; 10. Optional gzip / deflate decompression
; ----------------------------------------------------------------------------
.maybe_decompress:
    mov rax, [rbp - H_BUF_LEN]
    mov [rbp - H_WIRE_LEN], rax
    mov eax, [rbp - H_CONTENT_ENC]
    test eax, eax
    jz .finish_resp
    mov r13, [rbp - H_BUF_LEN]
    test r13, r13
    jz .finish_resp

    ; Initial decompression buffer: max(body_len * 8, 512 KB), capped at 4 MB
    lea r14, [r13 * 8]
    cmp r14, 512 * 1024
    jae .dec_cap_chk
    mov r14, 512 * 1024
.dec_cap_chk:
    cmp r14, HTTP_MAX_CAP
    jbe .dec_round
    mov r14, HTTP_MAX_CAP
.dec_round:
    add r14, 4095
    and r14, ~4095

.dec_try:
    mov rdi, r14
    call mem_alloc_pages
    test rax, rax
    jz .cleanup_fail
    mov r15, rax                ; dec_buf

    mov rdi, [rbp - H_BUF_PTR]
    mov rsi, [rbp - H_BUF_LEN]
    mov rdx, r15
    lea rcx, [r14 - 1]          ; reserve 1 byte for NUL terminator
    lea r8, [rbp - H_DEC_LEN]
    cmp dword [rbp - H_CONTENT_ENC], 1
    je .do_gzip
    call inflate_zlib
    test rax, rax
    jns .dec_ok
    ; Fallback: raw DEFLATE for servers sending raw deflate with Content-Encoding: deflate
    mov rdi, [rbp - H_BUF_PTR]
    mov rsi, [rbp - H_BUF_LEN]
    mov rdx, r15
    lea rcx, [r14 - 1]
    lea r8, [rbp - H_DEC_LEN]
    call inflate_raw
    test rax, rax
    jns .dec_ok
    jmp .dec_retry
.do_gzip:
    call inflate_gzip
    test rax, rax
    jns .dec_ok

.dec_retry:
    ; Free failed buffer; if < 4 MB, retry once at 4 MB in case output exceeded estimate
    mov rdi, r15
    mov rsi, r14
    call mem_free_pages
    cmp r14, HTTP_MAX_CAP
    jae .cleanup_fail
    mov r14, HTTP_MAX_CAP
    jmp .dec_try

.dec_ok:
    ; Swap in decompressed buffer
    mov rdi, [rbp - H_BUF_PTR]
    mov rsi, [rbp - H_BUF_CAP]
    call mem_free_pages
    mov [rbp - H_BUF_PTR], r15
    mov [rbp - H_BUF_CAP], r14
    mov rax, [rbp - H_DEC_LEN]
    mov [rbp - H_BUF_LEN], rax

; ----------------------------------------------------------------------------
; 11. Populate HttpResponse and return 0
; ----------------------------------------------------------------------------
.finish_resp:
    mov r12, [rbp - H_BUF_PTR]
    mov r13, [rbp - H_BUF_LEN]
    mov r14, [rbp - H_BUF_CAP]
    cmp r13, r14
    jae .skip_nul
    mov byte [r12 + r13], 0
.skip_nul:
    mov r15, [rbp - H_RESP]
    mov eax, [rbp - H_STATUS]
    mov [r15 + RESP_STATUS], eax
    mov eax, [rbp - H_USED_TLS]
    mov [r15 + RESP_USED_TLS], eax
    mov dword [r15 + RESP_USED_H2], 0
    mov eax, [rbp - H_CERT_OK]
    mov [r15 + RESP_CERT_VERIFIED], eax
    mov eax, [rbp - H_DNS_US]
    mov [r15 + RESP_DNS_US], eax
    mov eax, [rbp - H_TLS_US]
    mov [r15 + RESP_TLS_US], eax
    mov rax, [rbp - H_WIRE_LEN]
    mov [r15 + RESP_RAW_WIRE_LEN], rax
    mov [r15 + RESP_BODY_PTR], r12
    mov [r15 + RESP_BODY_LEN], r13
    mov [r15 + RESP_BODY_CAP], r14

    ; Copy final URL
    mov rcx, [rbp - H_CUR_URL_LEN]
    lea rdi, [r15 + RESP_FINAL_URL]
    lea rsi, [rbp - H_CUR_URL]
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    mov byte [r15 + RESP_FINAL_URL + rcx], 0
    mov [r15 + RESP_FINAL_URL_LEN], ecx

    call sys_now_us
    sub rax, [rbp - H_START_US]
    mov [r15 + RESP_ELAPSED_US], rax
    xor eax, eax
    jmp .ret

.cleanup_fail:
    cmp dword [rbp - H_USED_TLS], 0
    je .cf_sock
    cmp dword [rbp - H_FD], 0
    jl .cf_buf
    lea rdi, [rbp - H_TLS]
    call tls_close
.cf_sock:
    mov edi, [rbp - H_FD]
    test edi, edi
    js .cf_buf
    call sys_close
.cf_buf:
    mov rdi, [rbp - H_BUF_PTR]
    mov rsi, [rbp - H_BUF_CAP]
    test rdi, rdi
    jz .fail
    call mem_free_pages
.fail:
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

; ----------------------------------------------------------------------------
; http_fetch_batch_same_origin(rdi=base_url_ptr, rsi=paths_ptrs_arr,
;                              rdx=paths_lens_arr, rcx=resps_arr_ptrs, r8=count) -> rax
; Fetches up to 32 same-origin subresources concurrently over a cached HTTP/2
; connection in ONE multiplexed round-trip; falls back to sequential http_fetch
; for HTTP/1.1, file://, or mismatched origin. Transparently follows redirects.
; Returns 0 if at least 1 resource succeeded (or count==0), -1 otherwise.
; ----------------------------------------------------------------------------
%define B_BASE_URL      48      ; qword
%define B_PATHS         56      ; qword
%define B_PLENS         64      ; qword (dword[])
%define B_RESPS         72      ; qword (HttpResponse*[])
%define B_COUNT         80      ; dword
%define B_OK_CNT        84      ; dword
%define B_START_US      96      ; qword
%define B_ELAPSED_US    104     ; qword
%define B_URL_BUF       1136    ; 1024 bytes (URL_MAX_LEN)
%define B_REQS          2672    ; 32 * 48 = 1536 bytes (H2REQ array)
%define B_FRAME         2632    ; 40 + 2632 = 2672 (divisible by 16)

http_fetch_batch_same_origin:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, B_FRAME

    test r8, r8
    jz .ret_zero
    test rdi, rdi
    jz .ret_err
    test rsi, rsi
    jz .ret_err
    test rdx, rdx
    jz .ret_err
    test rcx, rcx
    jz .ret_err

    cmp r8, 32
    jbe .cnt_ok
    mov r8d, 32
.cnt_ok:
    mov [rbp - B_BASE_URL], rdi
    mov [rbp - B_PATHS], rsi
    mov [rbp - B_PLENS], rdx
    mov [rbp - B_RESPS], rcx
    mov [rbp - B_COUNT], r8d
    mov dword [rbp - B_OK_CNT], 0

    ; Check if cached connection is an active same-origin HTTP/2 connection
    mov rbx, rdi
    cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    jne .seq_fallback
    cmp dword [rel g_ka_active], 1
    jne .seq_fallback
    cmp dword [rel g_ka_scheme], SCHEME_HTTPS
    jne .seq_fallback
    mov eax, [rbx + URL_PORT]
    cmp eax, [rel g_ka_port]
    jne .seq_fallback
    cmp dword [rel g_ka_h2 + H2CONN_ACTIVE], 1
    jne .seq_fallback
    lea rdi, [rel g_ka_host]
    mov esi, [rel g_ka_host_len]
    lea rdx, [rbx + URL_HOST]
    mov ecx, [rbx + URL_HOST_LEN]
    call str_eq_ci
    test rax, rax
    jz .seq_fallback

    ; Build count H2REQ structs on stack
    call sys_now_us
    mov [rbp - B_START_US], rax

    xor r12d, r12d              ; i = 0
    mov r13, [rbp - B_PATHS]
    mov r14, [rbp - B_PLENS]
    mov r15, [rbp - B_RESPS]
.build_reqs:
    cmp r12d, [rbp - B_COUNT]
    jae .run_h2_batch
    imul rcx, r12, H2REQ_SIZE
    lea rdx, [rbp - B_REQS + rcx]
    mov rax, [r13 + r12*8]
    mov [rdx + H2REQ_PATH_PTR], rax
    mov eax, [r14 + r12*4]
    mov [rdx + H2REQ_PATH_LEN], eax
    mov dword [rdx + H2REQ_METHOD], HTTP_GET
    mov qword [rdx + H2REQ_BODY_PTR], 0
    mov qword [rdx + H2REQ_BODY_LEN], 0
    mov rax, [r15 + r12*8]
    mov [rdx + H2REQ_RESP_PTR], rax
    mov dword [rdx + H2REQ_STREAM_ID], 0
    mov dword [rdx + H2REQ_DONE], 0
    inc r12d
    jmp .build_reqs

.run_h2_batch:
    mov rbx, [rbp - B_BASE_URL]
    lea rdi, [rel g_ka_h2]
    lea rsi, [rbx + URL_HOST]
    mov edx, [rbx + URL_HOST_LEN]
    lea rcx, [rbp - B_REQS]
    mov r8d, [rbp - B_COUNT]
    call h2_fetch_multi
    mov r12, rax

    cmp dword [rel g_ka_h2 + H2CONN_ACTIVE], 0
    jne .batch_chk_rc
    call ka_close_cached

.batch_chk_rc:
    test r12, r12
    js .seq_fallback

    call sys_now_us
    sub rax, [rbp - B_START_US]
    mov [rbp - B_ELAPSED_US], rax

    ; Post-process each response: follow redirects or retry failed streams via http_fetch
    xor r12d, r12d
.post_lp:
    cmp r12d, [rbp - B_COUNT]
    jae .batch_done
    mov r15, [rbp - B_RESPS]
    mov r14, [r15 + r12*8]      ; resp
    mov eax, [r14 + RESP_STATUS]
    test eax, eax
    jz .retry_item              ; stream reset / incomplete -> fetch individually

    cmp eax, 301
    je .item_redir_chk
    cmp eax, 302
    je .item_redir_chk
    cmp eax, 303
    je .item_redir_chk
    cmp eax, 307
    je .item_redir_chk
    cmp eax, 308
    jne .item_ok

.item_redir_chk:
    cmp dword [r14 + RESP_FINAL_URL_LEN], 0
    je .item_ok
    ; Resolve redirect Location and fetch individually with http_fetch
    mov rdi, [rbp - B_BASE_URL]
    lea rsi, [r14 + RESP_FINAL_URL]
    mov edx, [r14 + RESP_FINAL_URL_LEN]
    lea rcx, [rbp - B_URL_BUF]
    mov r8d, URL_MAX_LEN
    call url_resolve
    mov r13, rax
    mov rdi, r14
    call http_response_free
    lea rdi, [rbp - B_URL_BUF]
    mov rsi, r13
    mov edx, HTTP_GET
    xor ecx, ecx
    xor r8d, r8d
    mov r9, r14
    call http_fetch
    test rax, rax
    js .post_next
    inc dword [rbp - B_OK_CNT]
    jmp .post_next

.retry_item:
    mov rdi, [rbp - B_BASE_URL]
    mov rax, [rbp - B_PATHS]
    mov rsi, [rax + r12*8]
    mov rax, [rbp - B_PLENS]
    mov edx, [rax + r12*4]
    lea rcx, [rbp - B_URL_BUF]
    mov r8d, URL_MAX_LEN
    call url_resolve
    lea rdi, [rbp - B_URL_BUF]
    mov rsi, rax
    mov edx, HTTP_GET
    xor ecx, ecx
    xor r8d, r8d
    mov r9, r14
    call http_fetch
    test rax, rax
    js .post_next
    inc dword [rbp - B_OK_CNT]
    jmp .post_next

.item_ok:
    mov rax, [rbp - B_ELAPSED_US]
    mov [r14 + RESP_ELAPSED_US], rax
    mov dword [r14 + RESP_DNS_US], 0
    ; Populate RESP_FINAL_URL from resolved base + path
    mov rdi, [rbp - B_BASE_URL]
    mov rax, [rbp - B_PATHS]
    mov rsi, [rax + r12*8]
    mov rax, [rbp - B_PLENS]
    mov edx, [rax + r12*4]
    lea rcx, [r14 + RESP_FINAL_URL]
    mov r8d, URL_MAX_LEN
    call url_resolve
    mov [r14 + RESP_FINAL_URL_LEN], eax
    inc dword [rbp - B_OK_CNT]

.post_next:
    inc r12d
    jmp .post_lp

; Fallback: resolve each path against base_url and fetch sequentially via http_fetch
.seq_fallback:
    xor r12d, r12d
.seq_lp:
    cmp r12d, [rbp - B_COUNT]
    jae .batch_done
    mov rdi, [rbp - B_BASE_URL]
    mov rax, [rbp - B_PATHS]
    mov rsi, [rax + r12*8]
    mov rax, [rbp - B_PLENS]
    mov edx, [rax + r12*4]
    lea rcx, [rbp - B_URL_BUF]
    mov r8d, URL_MAX_LEN
    call url_resolve
    mov r13, rax
    mov rax, [rbp - B_RESPS]
    mov r9, [rax + r12*8]
    lea rdi, [rbp - B_URL_BUF]
    mov rsi, r13
    mov edx, HTTP_GET
    xor ecx, ecx
    xor r8d, r8d
    call http_fetch
    test rax, rax
    js .seq_next
    inc dword [rbp - B_OK_CNT]
.seq_next:
    inc r12d
    jmp .seq_lp

.batch_done:
    cmp dword [rbp - B_OK_CNT], 0
    je .ret_err
.ret_zero:
    xor eax, eax
    jmp .batch_ret
.ret_err:
    mov rax, -1
.batch_ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
