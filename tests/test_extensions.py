#!/usr/bin/env python3
"""
Assemblium v0.8.0 Chrome Manifest V3 Extension Engine Verification Suite.

Assembles src/sys/extensions.asm, verifies <= 28 KB code+rodata budget,
links a standalone zero-libc x86-64 test driver against build/rel/{mem,util,sys}.o,
and validates:
  1. Unpacked MV3 loading (single & comma-separated directories)
  2. MV2 rejection with atomic rollback
  3. declarativeNetRequest (block, redirect, modifyHeaders, allow, priority, anchors, resourceTypes)
  4. Per-request DNR latency (< 10 us target)
  5. Content script CSS/JS URL pattern matching (<all_urls>, *.example.com, 127.0.0.1:port)
  6. chrome.storage.local KV get/set/overwrite/capacity
"""

import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD_DIR = os.path.join(ROOT, "build", "test_ext")
EXT_ASM = os.path.join(ROOT, "src", "sys", "extensions.asm")
EXT_OBJ = os.path.join(BUILD_DIR, "extensions.o")
DRIVER_ASM = os.path.join(BUILD_DIR, "driver.asm")
DRIVER_OBJ = os.path.join(BUILD_DIR, "driver.o")
DRIVER_BIN = os.path.join(BUILD_DIR, "test_ext_runner")

MAX_OBJ_BYTES = 28 * 1024  # 28 KB strict budget for .text + .rodata


def run_cmd(cmd, cwd=ROOT):
    res = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    if res.returncode != 0:
        print(f"COMMAND FAILED: {' '.join(cmd)}")
        print("STDOUT:\n" + res.stdout)
        print("STDERR:\n" + res.stderr)
        sys.exit(1)
    return res.stdout


def ensure_core_objs():
    objs = []
    for name in ("mem", "util", "sys"):
        rel_obj = os.path.join(ROOT, "build", "rel", f"{name}.o")
        if not os.path.exists(rel_obj):
            os.makedirs(os.path.dirname(rel_obj), exist_ok=True)
            run_cmd([
                "nasm", "-f", "elf64", "-Iinclude/",
                f"src/{name}.asm", "-o", rel_obj
            ])
        objs.append(rel_obj)
    return objs


def create_temp_test_extensions():
    # 1. Invalid MV2 extension (must be rejected cleanly)
    mv2_dir = os.path.join(BUILD_DIR, "bad_mv2")
    os.makedirs(mv2_dir, exist_ok=True)
    with open(os.path.join(mv2_dir, "manifest.json"), "w") as f:
        json.dump({
            "manifest_version": 2,
            "name": "Legacy MV2",
            "version": "0.1"
        }, f)

    # 2. Priority + exact anchor + specific host match-pattern MV3 extension
    prio_dir = os.path.join(BUILD_DIR, "prio_ext")
    os.makedirs(prio_dir, exist_ok=True)
    with open(os.path.join(prio_dir, "manifest.json"), "w") as f:
        json.dump({
            "manifest_version": 3,
            "name": "Priority & Pattern Test",
            "version": "1.2.3",
            "permissions": ["declarativeNetRequest", "activeTab"],
            "declarative_net_request": {
                "rule_resources": [
                    {"id": "r1", "enabled": True, "path": "rules.json"}
                ]
            },
            "content_scripts": [
                {
                    "matches": [
                        "https://*.example.com/*",
                        "http://127.0.0.1/*"
                    ],
                    "css": ["custom.css"],
                    "run_at": "document_start"
                }
            ]
        }, f, indent=2)
    with open(os.path.join(prio_dir, "rules.json"), "w") as f:
        json.dump([
            {
                "id": 100,
                "priority": 1,
                "action": {"type": "block"},
                "condition": {
                    "urlFilter": "||prio.test^",
                    "resourceTypes": ["script"]
                }
            },
            {
                "id": 101,
                "priority": 10,
                "action": {
                    "type": "redirect",
                    "redirect": {"url": "http://127.0.0.1/ok.js"}
                },
                "condition": {
                    "urlFilter": "||prio.test/override.js",
                    "resourceTypes": ["script"]
                }
            },
            {
                "id": 102,
                "priority": 5,
                "action": {"type": "block"},
                "condition": {
                    "urlFilter": "|https://exact.test/only|",
                    "resourceTypes": ["main_frame", "other"]
                }
            }
        ], f, indent=2)
    with open(os.path.join(prio_dir, "custom.css"), "w") as f:
        f.write(".custom-match { outline: 2px solid #00ff88; }\n")

    # 3. Stress extension with 500 DNR rules to test full 512-rule capacity & <10us latency
    stress_dir = os.path.join(BUILD_DIR, "stress_500")
    os.makedirs(stress_dir, exist_ok=True)
    with open(os.path.join(stress_dir, "manifest.json"), "w") as f:
        json.dump({
            "manifest_version": 3,
            "name": "Stress 500 DNR",
            "version": "1.0.0",
            "permissions": ["declarativeNetRequest"],
            "declarative_net_request": {
                "rule_resources": [
                    {"id": "stress", "enabled": True, "path": "rules.json"}
                ]
            }
        }, f)
    stress_rules = []
    for i in range(1, 501):
        stress_rules.append({
            "id": 1000 + i,
            "priority": 1,
            "action": {"type": "block"},
            "condition": {
                "urlFilter": f"||tracker{i}.ads.invalid^",
                "resourceTypes": ["script", "image", "xmlhttprequest", "other"]
            }
        })
    with open(os.path.join(stress_dir, "rules.json"), "w") as f:
        json.dump(stress_rules, f)


def generate_driver_asm():
    asm = r"""
%include "syscall.inc"

extern ext_init, ext_load_dir, ext_get_loaded_count, ext_get_blocked_count
extern ext_reset_page_stats, ext_get_ext_name, ext_check_request
extern ext_match_content_css, ext_match_content_js
extern ext_storage_set, ext_storage_get
extern sys_write_all, sys_now_us, sys_exit
extern u64_to_dec, i64_to_dec, print_cstr, print_str, str_find_substr

section .rodata
dir_combo:      db "demo/extensions/assemblium-adblock,demo/extensions/assemblium-darkmode", 0
dir_bad_mv2:    db "build/test_ext/bad_mv2", 0
dir_prio:       db "build/test_ext/prio_ext", 0
dir_stress:     db "build/test_ext/stress_500", 0
dir_dark:       db "demo/extensions/assemblium-darkmode", 0

n_ad_css:       db ".ad-banner"
n_ad_css_l      equ $ - n_ad_css
n_dk_css:       db "#0d1117"
n_dk_css_l      equ $ - n_dk_css
n_ad_js:        db "__assembliumAdblockActive"
n_ad_js_l       equ $ - n_ad_js
n_dk_js:        db "data-assemblium-dark"
n_dk_js_l       equ $ - n_dk_js
u_stress_hit:   db "https://sub.tracker500.ads.invalid/p.js"
u_stress_hit_l  equ $ - u_stress_hit

u_dblclick:     db "https://ad.doubleclick.net/pixel.js"
u_dblclick_l    equ $ - u_dblclick
u_gsynd:        db "HTTPS://PAGEAD2.GOOGLESYNDICATION.COM/pagead/js/adsbygoogle.js"
u_gsynd_l       equ $ - u_gsynd
u_ga:           db "https://www.google-analytics.com/analytics.js"
u_ga_l          equ $ - u_ga
u_adsvc:        db "https://adservice.google.com/adsid/integrator.js"
u_adsvc_l       equ $ - u_adsvc
u_exads:        db "http://ads.example.test/banner.png"
u_exads_l       equ $ - u_exads
u_tracker:      db "https://cdn.site.org/js/v3/tracker.js?id=99"
u_tracker_l     equ $ - u_tracker
u_banner:       db "https://news.site.org/img/top-ad-banner-728x90.jpg"
u_banner_l      equ $ - u_banner

u_not_dbl:      db "https://notdoubleclick.net/app.js"
u_not_dbl_l     equ $ - u_not_dbl
u_evil_dbl:     db "https://doubleclick.net.legit.org/app.js"
u_evil_dbl_l    equ $ - u_evil_dbl
u_q_dbl:        db "https://example.com/?ref=doubleclick.net"
u_q_dbl_l       equ $ - u_q_dbl
u_dbl_main:     db "https://doubleclick.net/page.html"
u_dbl_main_l    equ $ - u_dbl_main

u_redir:        db "https://redirect.example.test/legacy.js"
u_redir_l       equ $ - u_redir
u_modhdr:       db "https://privacy.example.test/api/v1"
u_modhdr_l      equ $ - u_modhdr
u_clean:        db "https://example.com/index.html"
u_clean_l       equ $ - u_clean

u_prio_ov:      db "https://prio.test/override.js"
u_prio_ov_l     equ $ - u_prio_ov
u_prio_blk:     db "https://prio.test/other.js"
u_prio_blk_l    equ $ - u_prio_blk
u_exact_hit:    db "https://exact.test/only"
u_exact_hit_l   equ $ - u_exact_hit
u_exact_miss:   db "https://exact.test/only/more"
u_exact_miss_l  equ $ - u_exact_miss

u_cs_sub:       db "https://sub.example.com/article"
u_cs_sub_l      equ $ - u_cs_sub
u_cs_local:     db "http://127.0.0.1:8080/page"
u_cs_local_l    equ $ - u_cs_local
u_cs_other:     db "https://other.org/page"
u_cs_other_l    equ $ - u_cs_other

k_missing:      db "missing"
k_theme:        db "theme"
v_dark:         db "dark"
v_amoled:       db "amoled-black"
k_pref:         db "k_"

s_nl:           db 10, 0
s_eq:           db "=", 0
s_sep:          db "|", 0
s_load_combo:   db "LOAD_COMBO=", 0
s_cnt_2:        db "COUNT_2=", 0
s_name0:        db "NAME0=", 0
s_name1:        db "NAME1=", 0
s_name_bad:     db "NAME_BAD=", 0
s_load_mv2:     db "LOAD_MV2=", 0
s_cnt_after_mv2: db "COUNT_AFTER_MV2=", 0
s_dnr_res:      db "DNR_RESULTS=", 0
s_redir_url:    db "REDIR_URL=", 0
s_redir_len:    db "REDIR_LEN=", 0
s_blk_cnt:      db "BLOCKED_COUNT=", 0
s_blk_reset:    db "BLOCKED_RESET=", 0
s_prio_res:     db "PRIO_RESULTS=", 0
s_prio_redir:   db "PRIO_REDIR=", 0
s_cs_sub_css:   db "CS_SUB_CSS=", 0
s_cs_sub_js:    db "CS_SUB_JS=", 0
s_cs_loc_css:   db "CS_LOC_CSS=", 0
s_cs_oth_css:   db "CS_OTH_CSS=", 0
s_kv_miss:      db "KV_MISS=", 0
s_kv_v1:        db "KV_V1=", 0
s_kv_v2:        db "KV_V2=", 0
s_kv_full:      db "KV_FULL=", 0
s_cs_content:   db "CS_CONTENT=", 0
s_cap8:         db "CAP8_LOAD=", 0
s_cap9:         db "CAP9_REJECT=", 0
s_stress_hit:   db "STRESS500_HIT=", 0
s_bench_us:     db "BENCH_10000_US=", 0
s_bench512_us:  db "BENCH512_10000_US=", 0

section .bss
align 8
redir_buf:      resb 256
out_ptr:        resq 1
out_len:        resq 1
num_buf:        resb 32
key_buf:        resb 32

section .text
global _start

out_cstr:
    mov rsi, rdi
    mov edi, STDOUT_FD
    jmp print_cstr

out_str:
    mov rdx, rsi
    mov rsi, rdi
    mov edi, STDOUT_FD
    jmp print_str

print_num_i64:
    lea rsi, [rel num_buf]
    call i64_to_dec
    lea rdi, [rel num_buf]
    jmp out_cstr

print_nl:
    lea rdi, [rel s_nl]
    jmp out_cstr

; Helper: check_and_emit(rdi=url, esi=len, edx=rtype) -> prints digit + '|'
check_emit:
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request
    mov rdi, rax
    call print_num_i64
    lea rdi, [rel s_sep]
    jmp out_cstr

_start:
    and rsp, ~15

    ; 1. Init & comma-separated load of both real MV3 demo extensions
    call ext_init
    lea rdi, [rel dir_combo]
    call ext_load_dir
    mov r12, rax

    lea rdi, [rel s_load_combo]
    call out_cstr
    mov rdi, r12
    call print_num_i64
    call print_nl

    lea rdi, [rel s_cnt_2]
    call out_cstr
    call ext_get_loaded_count
    mov edi, eax
    call print_num_i64
    call print_nl

    ; Names
    xor edi, edi
    lea rsi, [rel out_ptr]
    lea rdx, [rel out_len]
    call ext_get_ext_name
    lea rdi, [rel s_name0]
    call out_cstr
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    call out_str
    call print_nl

    mov edi, 1
    lea rsi, [rel out_ptr]
    lea rdx, [rel out_len]
    call ext_get_ext_name
    lea rdi, [rel s_name1]
    call out_cstr
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    call out_str
    call print_nl

    mov edi, 2
    lea rsi, [rel out_ptr]
    lea rdx, [rel out_len]
    call ext_get_ext_name
    mov r12d, eax
    lea rdi, [rel s_name_bad]
    call out_cstr
    mov edi, r12d
    call print_num_i64
    call print_nl

    ; 2. Reject MV2 manifest
    lea rdi, [rel dir_bad_mv2]
    call ext_load_dir
    mov r12, rax
    lea rdi, [rel s_load_mv2]
    call out_cstr
    mov rdi, r12
    call print_num_i64
    call print_nl

    lea rdi, [rel s_cnt_after_mv2]
    call out_cstr
    call ext_get_loaded_count
    mov edi, eax
    call print_num_i64
    call print_nl

    ; 3. DNR checks (14 cases)
    lea rdi, [rel s_dnr_res]
    call out_cstr

    lea rdi, [rel u_dblclick]
    mov esi, u_dblclick_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_gsynd]
    mov esi, u_gsynd_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_ga]
    mov esi, u_ga_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_adsvc]
    mov esi, u_adsvc_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_exads]
    mov esi, u_exads_l
    mov edx, 3
    call check_emit

    lea rdi, [rel u_tracker]
    mov esi, u_tracker_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_banner]
    mov esi, u_banner_l
    mov edx, 3
    call check_emit

    lea rdi, [rel u_not_dbl]
    mov esi, u_not_dbl_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_evil_dbl]
    mov esi, u_evil_dbl_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_q_dbl]
    mov esi, u_q_dbl_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_dbl_main]
    mov esi, u_dbl_main_l
    xor edx, edx
    call check_emit

    lea rdi, [rel u_modhdr]
    mov esi, u_modhdr_l
    mov edx, 4
    call check_emit

    lea rdi, [rel u_clean]
    mov esi, u_clean_l
    xor edx, edx
    call check_emit

    ; Redirect check (capture both return and edx len)
    lea rdi, [rel u_redir]
    mov esi, u_redir_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request
    mov r12, rax
    mov r13d, edx
    mov rdi, r12
    call print_num_i64
    call print_nl

    lea rdi, [rel s_redir_url]
    call out_cstr
    lea rdi, [rel redir_buf]
    call out_cstr
    call print_nl

    lea rdi, [rel s_redir_len]
    call out_cstr
    mov edi, r13d
    call print_num_i64
    call print_nl

    ; Blocked count & reset
    lea rdi, [rel s_blk_cnt]
    call out_cstr
    call ext_get_blocked_count
    mov edi, eax
    call print_num_i64
    call print_nl

    call ext_reset_page_stats
    lea rdi, [rel s_blk_reset]
    call out_cstr
    call ext_get_blocked_count
    mov edi, eax
    call print_num_i64
    call print_nl

    ; 4. Load prio_ext & test priority + exact anchor
    lea rdi, [rel dir_prio]
    call ext_load_dir

    lea rdi, [rel s_prio_res]
    call out_cstr

    lea rdi, [rel u_prio_ov]
    mov esi, u_prio_ov_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request
    mov rdi, rax
    call print_num_i64
    lea rdi, [rel s_sep]
    call out_cstr

    lea rdi, [rel u_prio_blk]
    mov esi, u_prio_blk_l
    mov edx, 2
    call check_emit

    lea rdi, [rel u_exact_hit]
    mov esi, u_exact_hit_l
    xor edx, edx
    call check_emit

    lea rdi, [rel u_exact_miss]
    mov esi, u_exact_miss_l
    xor edx, edx
    call check_emit
    call print_nl

    lea rdi, [rel s_prio_redir]
    call out_cstr
    lea rdi, [rel redir_buf]
    call out_cstr
    call print_nl

    ; 5. Content scripts CSS/JS matching
    ; 5a. sub.example.com CSS (expect 3)
    lea rdi, [rel s_cs_sub_css]
    call out_cstr
    xor ebx, ebx
.sub_css:
    lea rdi, [rel u_cs_sub]
    mov esi, u_cs_sub_l
    mov edx, ebx
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_css
    test eax, eax
    jz .sub_css_done
    mov rdi, [rel out_len]
    call print_num_i64
    lea rdi, [rel s_sep]
    call out_cstr
    inc ebx
    jmp .sub_css
.sub_css_done:
    mov edi, ebx
    call print_num_i64
    call print_nl

    ; 5b. sub.example.com JS (expect 2)
    lea rdi, [rel s_cs_sub_js]
    call out_cstr
    xor ebx, ebx
.sub_js:
    lea rdi, [rel u_cs_sub]
    mov esi, u_cs_sub_l
    mov edx, ebx
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_js
    test eax, eax
    jz .sub_js_done
    mov rdi, [rel out_len]
    call print_num_i64
    lea rdi, [rel s_sep]
    call out_cstr
    inc ebx
    jmp .sub_js
.sub_js_done:
    mov edi, ebx
    call print_num_i64
    call print_nl

    ; 5c. 127.0.0.1:8080 CSS (expect 3)
    lea rdi, [rel s_cs_loc_css]
    call out_cstr
    xor ebx, ebx
.loc_css:
    lea rdi, [rel u_cs_local]
    mov esi, u_cs_local_l
    mov edx, ebx
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_css
    test eax, eax
    jz .loc_css_done
    inc ebx
    jmp .loc_css
.loc_css_done:
    mov edi, ebx
    call print_num_i64
    call print_nl

    ; 5d. other.org CSS (expect 2)
    lea rdi, [rel s_cs_oth_css]
    call out_cstr
    xor ebx, ebx
.oth_css:
    lea rdi, [rel u_cs_other]
    mov esi, u_cs_other_l
    mov edx, ebx
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_css
    test eax, eax
    jz .oth_css_done
    inc ebx
    jmp .oth_css
.oth_css_done:
    mov edi, ebx
    call print_num_i64
    call print_nl

    ; 5e. Verify actual cached CSS/JS content substrings
    lea rdi, [rel s_cs_content]
    call out_cstr
    ; CSS 0 contains ".ad-banner"
    lea rdi, [rel u_cs_sub]
    mov esi, u_cs_sub_l
    xor edx, edx
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_css
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    lea rdx, [rel n_ad_css]
    mov ecx, n_ad_css_l
    call str_find_substr
    test rax, rax
    setns al
    movzx edi, al
    call print_num_i64
    ; CSS 1 contains "#0d1117"
    lea rdi, [rel u_cs_sub]
    mov esi, u_cs_sub_l
    mov edx, 1
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_css
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    lea rdx, [rel n_dk_css]
    mov ecx, n_dk_css_l
    call str_find_substr
    test rax, rax
    setns al
    movzx edi, al
    call print_num_i64
    ; JS 0 contains "__assembliumAdblockActive"
    lea rdi, [rel u_cs_sub]
    mov esi, u_cs_sub_l
    xor edx, edx
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_js
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    lea rdx, [rel n_ad_js]
    mov ecx, n_ad_js_l
    call str_find_substr
    test rax, rax
    setns al
    movzx edi, al
    call print_num_i64
    ; JS 1 contains "data-assemblium-dark"
    lea rdi, [rel u_cs_sub]
    mov esi, u_cs_sub_l
    mov edx, 1
    lea rcx, [rel out_ptr]
    lea r8, [rel out_len]
    call ext_match_content_js
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    lea rdx, [rel n_dk_js]
    mov ecx, n_dk_js_l
    call str_find_substr
    test rax, rax
    setns al
    movzx edi, al
    call print_num_i64
    call print_nl

    ; 6. chrome.storage.local KV store
    lea rdi, [rel k_missing]
    mov esi, 7
    lea rdx, [rel out_ptr]
    lea rcx, [rel out_len]
    call ext_storage_get
    mov r12d, eax
    lea rdi, [rel s_kv_miss]
    call out_cstr
    mov edi, r12d
    call print_num_i64
    call print_nl

    lea rdi, [rel k_theme]
    mov esi, 5
    lea rdx, [rel v_dark]
    mov ecx, 4
    call ext_storage_set

    lea rdi, [rel k_theme]
    mov esi, 5
    lea rdx, [rel out_ptr]
    lea rcx, [rel out_len]
    call ext_storage_get
    lea rdi, [rel s_kv_v1]
    call out_cstr
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    call out_str
    call print_nl

    ; Overwrite same key
    lea rdi, [rel k_theme]
    mov esi, 5
    lea rdx, [rel v_amoled]
    mov ecx, 12
    call ext_storage_set

    lea rdi, [rel k_theme]
    mov esi, 5
    lea rdx, [rel out_ptr]
    lea rcx, [rel out_len]
    call ext_storage_get
    lea rdi, [rel s_kv_v2]
    call out_cstr
    mov rdi, [rel out_ptr]
    mov rsi, [rel out_len]
    call out_str
    call print_nl

    ; Fill remaining 63 keys + verify 65th fails (-1)
    mov ebx, 1
.kv_fill:
    cmp ebx, 65
    jae .kv_fill_done
    mov word [rel key_buf], "k_"
    mov edi, ebx
    lea rsi, [rel key_buf + 2]
    call u64_to_dec
    add eax, 2
    lea rdi, [rel key_buf]
    mov esi, eax
    lea rdx, [rel v_dark]
    mov ecx, 4
    call ext_storage_set
    mov r12, rax                ; keep last result (64th call -> 65th unique key -> -1)
    inc ebx
    jmp .kv_fill
.kv_fill_done:
    lea rdi, [rel s_kv_full]
    call out_cstr
    mov rdi, r12
    call print_num_i64
    call print_nl

    ; 7. DNR Latency Benchmark: 10,000 requests (2500 x 4 mixed URLs)
    call sys_now_us
    mov r14, rax
    mov ebx, 2500
.bench_loop:
    lea rdi, [rel u_dblclick]
    mov esi, u_dblclick_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    lea rdi, [rel u_tracker]
    mov esi, u_tracker_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    lea rdi, [rel u_redir]
    mov esi, u_redir_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    lea rdi, [rel u_clean]
    mov esi, u_clean_l
    xor edx, edx
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    dec ebx
    jnz .bench_loop
    call sys_now_us
    sub rax, r14
    mov r14, rax

    lea rdi, [rel s_bench_us]
    call out_cstr
    mov rdi, r14
    call print_num_i64
    call print_nl

    ; 8. Load stress_500 + fill to 8 concurrent extensions + verify 9th rejected (-1)
    lea rdi, [rel dir_stress]
    call ext_load_dir           ; 4th extension (+500 rules -> 512 total!)
    lea rdi, [rel dir_dark]
    call ext_load_dir           ; 5th
    lea rdi, [rel dir_dark]
    call ext_load_dir           ; 6th
    lea rdi, [rel dir_dark]
    call ext_load_dir           ; 7th
    lea rdi, [rel dir_dark]
    call ext_load_dir           ; 8th
    mov r12, rax
    lea rdi, [rel s_cap8]
    call out_cstr
    call ext_get_loaded_count
    mov edi, eax
    call print_num_i64
    call print_nl

    lea rdi, [rel dir_dark]
    call ext_load_dir           ; 9th must return -1
    mov r12, rax
    lea rdi, [rel s_cap9]
    call out_cstr
    mov rdi, r12
    call print_num_i64
    call print_nl

    ; Verify 512th rule matches
    lea rdi, [rel u_stress_hit]
    mov esi, u_stress_hit_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request
    mov r12, rax
    lea rdi, [rel s_stress_hit]
    call out_cstr
    mov rdi, r12
    call print_num_i64
    call print_nl

    ; 9. Full 512-rule DNR latency benchmark (10,000 worst-case requests)
    call sys_now_us
    mov r14, rax
    mov ebx, 2500
.bench512:
    lea rdi, [rel u_stress_hit]
    mov esi, u_stress_hit_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    lea rdi, [rel u_clean]
    mov esi, u_clean_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    lea rdi, [rel u_dblclick]
    mov esi, u_dblclick_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    lea rdi, [rel u_redir]
    mov esi, u_redir_l
    mov edx, 2
    lea rcx, [rel redir_buf]
    mov r8d, 256
    call ext_check_request

    dec ebx
    jnz .bench512
    call sys_now_us
    sub rax, r14
    mov r14, rax

    lea rdi, [rel s_bench512_us]
    call out_cstr
    mov rdi, r14
    call print_num_i64
    call print_nl

    xor edi, edi
    call sys_exit
"""
    with open(DRIVER_ASM, "w") as f:
        f.write(asm)


def check_obj_size():
    out = run_cmd(["size", EXT_OBJ])
    lines = out.strip().splitlines()
    parts = lines[1].split()
    text_rodata = int(parts[0])
    data_sz = int(parts[1])
    bss_sz = int(parts[2])
    print(f"[SIZE] extensions.o: .text+.rodata = {text_rodata} B ({text_rodata/1024:.2f} KB), "
          f".data = {data_sz} B, .bss = {bss_sz} B (budget <= {MAX_OBJ_BYTES} B)")
    assert text_rodata + data_sz <= MAX_OBJ_BYTES, (
        f"Size budget exceeded: {text_rodata + data_sz} > {MAX_OBJ_BYTES}"
    )
    return text_rodata, data_sz, bss_sz


def main():
    os.makedirs(BUILD_DIR, exist_ok=True)
    core_objs = ensure_core_objs()

    # Assemble extensions.asm
    run_cmd(["nasm", "-f", "elf64", "-Iinclude/", EXT_ASM, "-o", EXT_OBJ])
    text_rodata, data_sz, bss_sz = check_obj_size()

    # Prepare temp fixture extensions & test driver
    create_temp_test_extensions()
    generate_driver_asm()

    run_cmd(["nasm", "-f", "elf64", "-Iinclude/", DRIVER_ASM, "-o", DRIVER_OBJ])
    run_cmd([
        "ld", "--nostdlib", "-static", "-z", "noexecstack",
        "-o", DRIVER_BIN, DRIVER_OBJ, EXT_OBJ, *core_objs
    ])

    out = run_cmd([DRIVER_BIN])
    kv = {}
    for line in out.strip().splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            kv[k.strip()] = v.strip()

    # Verify all assertions
    assert kv["LOAD_COMBO"] == "0", f"Comma-separated load failed: {kv}"
    assert kv["COUNT_2"] == "2", f"Expected 2 loaded extensions: {kv}"
    assert kv["NAME0"] == "Assemblium AdBlock", f"Bad ext 0 name: {kv}"
    assert kv["NAME1"] == "Assemblium Dark Mode", f"Bad ext 1 name: {kv}"
    assert kv["NAME_BAD"] == "0", f"Out-of-range ext name should return 0: {kv}"

    assert kv["LOAD_MV2"] == "-1", f"MV2 manifest must be rejected: {kv}"
    assert kv["COUNT_AFTER_MV2"] == "2", f"MV2 rollback failed: {kv}"

    # Expected 14 DNR outcomes:
    # 7 blocks (1), 4 allows (0), 1 modifyHeaders (3), 1 allow (0), 1 redirect (2)
    expected_dnr = "1|1|1|1|1|1|1|0|0|0|0|3|0|2"
    assert kv["DNR_RESULTS"] == expected_dnr, (
        f"DNR mismatch:\n  got:      {kv['DNR_RESULTS']}\n  expected: {expected_dnr}"
    )
    assert kv["REDIR_URL"] == "http://127.0.0.1/clean-script.js", f"Bad redirect URL: {kv}"
    assert kv["REDIR_LEN"] == str(len("http://127.0.0.1/clean-script.js")), f"Bad redirect len: {kv}"
    assert kv["BLOCKED_COUNT"] == "7", f"Expected 7 blocked requests: {kv}"
    assert kv["BLOCKED_RESET"] == "0", f"Blocked count reset failed: {kv}"

    # Priority & exact anchor checks:
    # prio_ov -> 2 (redirect wins over lower-priority block), prio_blk -> 1, exact_hit -> 1, exact_miss -> 0
    assert kv["PRIO_RESULTS"] == "2|1|1|0|", f"Priority/anchor mismatch: {kv['PRIO_RESULTS']}"
    assert kv["PRIO_REDIR"] == "http://127.0.0.1/ok.js", f"Bad priority redirect URL: {kv}"

    # Content scripts CSS/JS matching checks
    sub_css_parts = kv["CS_SUB_CSS"].split("|")
    assert sub_css_parts[-1] == "3", f"Expected 3 CSS matches on sub.example.com: {kv['CS_SUB_CSS']}"
    assert all(int(x) > 10 for x in sub_css_parts[:-1]), f"Empty CSS payload: {kv['CS_SUB_CSS']}"

    sub_js_parts = kv["CS_SUB_JS"].split("|")
    assert sub_js_parts[-1] == "2", f"Expected 2 JS matches on sub.example.com: {kv['CS_SUB_JS']}"
    assert all(int(x) > 10 for x in sub_js_parts[:-1]), f"Empty JS payload: {kv['CS_SUB_JS']}"

    assert kv["CS_LOC_CSS"] == "3", f"Expected 3 CSS matches on 127.0.0.1:8080: {kv['CS_LOC_CSS']}"
    assert kv["CS_OTH_CSS"] == "2", f"Expected 2 CSS matches on other.org: {kv['CS_OTH_CSS']}"
    assert kv["CS_CONTENT"] == "1111", f"Content script payload body mismatch: {kv['CS_CONTENT']}"

    # chrome.storage.local KV checks
    assert kv["KV_MISS"] == "0", f"Missing key should return 0: {kv}"
    assert kv["KV_V1"] == "dark", f"KV initial value mismatch: {kv}"
    assert kv["KV_V2"] == "amoled-black", f"KV overwrite mismatch: {kv}"
    assert kv["KV_FULL"] == "-1", f"65th KV key must return -1 (full): {kv}"

    # 8-extension concurrency cap + 512-rule capacity checks
    assert kv["CAP8_LOAD"] == "8", f"Expected 8 loaded extensions: {kv}"
    assert kv["CAP9_REJECT"] == "-1", f"9th extension must be rejected (-1): {kv}"
    assert kv["STRESS500_HIT"] == "1", f"512th DNR rule must block: {kv}"

    # DNR latency checks (< 10 us per request!)
    total_us = int(kv["BENCH_10000_US"])
    avg_us = total_us / 10000.0
    print(f"[PERF] 10,000 DNR requests (12 rules) in {total_us} us -> {avg_us:.3f} us/request (target < 10.0 us)")
    assert avg_us < 10.0, f"DNR latency too high: {avg_us:.3f} us >= 10.0 us"

    total512_us = int(kv["BENCH512_10000_US"])
    avg512_us = total512_us / 10000.0
    print(f"[PERF] 10,000 DNR requests (512 rules) in {total512_us} us -> {avg512_us:.3f} us/request (target < 10.0 us)")
    assert avg512_us < 10.0, f"512-rule DNR latency too high: {avg512_us:.3f} us >= 10.0 us"

    # Verify demo extension JSON files are valid JSON
    for rel in (
        "demo/extensions/assemblium-adblock/manifest.json",
        "demo/extensions/assemblium-adblock/rules.json",
        "demo/extensions/assemblium-darkmode/manifest.json",
    ):
        with open(os.path.join(ROOT, rel)) as f:
            json.load(f)

    print("ALL MV3 EXTENSION ENGINE TESTS PASSED!")


if __name__ == "__main__":
    main()
