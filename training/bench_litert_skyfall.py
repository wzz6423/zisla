#!/usr/bin/env python3
"""Reusable head-to-head local benchmark for LiteRT-LM (.litertlm) models
against the exact GliderCore C ABI and V3/V3.5 evaluation suites.

Usage:
  uv run --python 3.12 --with datasets --with pillow --with huggingface_hub \
    python training/bench_litert_skyfall.py --smoke
"""
from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import statistics
import sys
import tempfile
import threading
import time
from io import BytesIO
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_v3_notebooks as v3_nb  # noqa: E402

NS: dict = {}
exec(v3_nb.CELL_PROTOCOL, NS)
exec(v3_nb.CELL_DATASET, NS)

MODEL_IDS = NS["MODEL_IDS"]
ROUTE_ORDER = NS["ROUTE_ORDER"]
parse_decomposed_steps = NS["parse_decomposed_steps"]
decompose_prompt_text = NS["decompose_prompt_text"]
_build_bilingual_split = NS["_build_bilingual_split"]
build_real_screen2ax_splits = NS["build_real_screen2ax_splits"]
load_screenspot_v2 = NS["load_screenspot_v2"]

DEFAULT_MODEL = str(
    Path.home()
    / "Library/Application Support/zisla-debug/Glider/models/zisla-glider-gemma-4-E2B_coreai_4k.litertlm"
)
DEFAULT_CACHE = str(
    Path.home() / "Library/Application Support/zisla-debug/Glider/models/litert-cache"
)
ROUTE_LETTERS = {
    "click": "c", "press": "p", "type": "y", "scroll": "s",
    "open": "o", "answer": "a", "decline": "d", "ask": "k",
}

B4_OOD_ZH_EN = [
    ("decompose", "zh", "打开微信里的文件传输助手并发送"),
    ("decompose", "zh", "在飞书切换到日历并新建会议"),
    ("decompose", "zh", "在Xcode点开导航栏并构建项目"),
    ("decompose", "zh", "打开访达下载目录并按修改时间排序"),
    ("decompose", "zh", "进入系统设置并关闭蓝牙"),
    ("decompose", "zh", "在网易云音乐搜索周杰伦的稻香并播放"),
    ("decompose", "en", "open Notion sidebar and duplicate the page"),
    ("decompose", "en", "in Slack switch to Threads and mute notifications"),
    ("decompose", "en", "in Finder click Downloads and sort by Date Modified"),
    ("route", "zh", "帮我把这份合同发给老板"),
    ("route", "zh", "向下滚动查看电池健康"),
    ("route", "en", "press cmd+l to focus the address bar"),
]
B4_ROUTE_GOLD = {
    "帮我把这份合同发给老板": "ask",
    "向下滚动查看电池健康": "scroll",
    "press cmd+l to focus the address bar": "press",
}


def prefix_text(lines: str) -> str:
    return (
        "<|turn>system\n"
        "You pick the UI element for the next step of a task. "
        'Elements of the frontmost screen, one per line as id role "label":\n'
        f"{lines}\n"
        "If no listed element fits the task, answer none.\n"
        "Reply with only the element id (a single letter), or none.<turn|>\n"
        "<|turn>user\n"
    )


def suffix_text(task: str) -> str:
    return f"{task}<turn|>\n<|turn>model\n"


def router_prefix_text(app_name: str | None, summary: str, use_letters: bool) -> str:
    text = "<|turn>system\nYou route one request to the Glider action that fulfils it.\n"
    if app_name:
        text += f"Frontmost app: {app_name}\n"
    if summary:
        text += f"Screen: {summary}\n"
    text += (
        "Routes: click = point at an element on the screen; "
        "press = a keyboard key or shortcut (cmd+l focuses a browser's address or search field); "
        "type = write text into a field; scroll = scroll the page up or down; "
        "open = open an app, or switch to an app the request implies "
        "(a 'show me the X' or 'show the X' request asks about something on the screen, not for an app); "
        "answer = answer a question about what is on the screen; "
        "decline = the screen cannot fulfil it; ask = unclear, ask the user.\n"
    )
    if use_letters:
        letters = ", ".join(f"{ROUTE_LETTERS[r]} = {r}" for r in ROUTE_ORDER)
        text += f"Answer with exactly one of the letters: {letters}.\n"
    else:
        text += f"Answer with exactly one of: {', '.join(ROUTE_ORDER)}.\n"
    return text + "<turn|>\n"


def ground_message(image_path: str, target: str) -> str:
    return json.dumps(
        {
            "content": [
                {"path": str(Path(image_path).resolve()), "type": "image"},
                {"text": f"Point to the {target}.", "type": "text"},
            ],
            "role": "user",
        },
        sort_keys=True,
        separators=(",", ":"),
        ensure_ascii=False,
    )


def text_message(text: str) -> str:
    return json.dumps(
        {"content": [{"text": text, "type": "text"}], "role": "user"},
        sort_keys=True,
        separators=(",", ":"),
        ensure_ascii=False,
    )


def ground_point(raw: str):
    m = re.search(r"\[\s*(\d+)\s*,\s*(\d+)\s*\]", raw or "")
    return (int(m.group(1)), int(m.group(2))) if m else None


def point_in_box(pt, box_norm) -> bool:
    if pt is None:
        return False
    py, px = pt[0] / 1000.0, pt[1] / 1000.0
    x1, y1, x2, y2 = box_norm
    return (x1 <= px <= x2) and (y1 <= py <= y2)


def text_from_message(message: str) -> str:
    obj = json.loads(message)
    content = obj.get("content", "")
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "".join(p.get("text", "") for p in content if isinstance(p, dict) and p.get("type") == "text")
    return ""


def _auto_find_lib() -> str:
    repo_root = HERE.parent
    candidates = list((repo_root / "mac/dist").glob("**/liblitert-lm.dylib"))
    candidates += list((repo_root / "mac/.build/glider").glob("**/liblitert-lm.dylib"))
    if candidates:
        return str(candidates[0])
    raise FileNotFoundError("Pass --lib /path/to/liblitert-lm.dylib")


STREAM_CB = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p)


class LitertEngine:
    def __init__(self, model_path: str, lib_path: str, dispatch_dir: str, cache_dir: str):
        os.makedirs(cache_dir, exist_ok=True)
        self.lib = ctypes.CDLL(lib_path)
        self._bind()
        self.engine = ctypes.c_void_p()
        settings = ctypes.c_void_p()
        t0 = time.perf_counter()
        self._check(
            self.lib.litert_lm_engine_settings_create(
                model_path.encode(), b"npu", b"gpu", b"cpu", ctypes.byref(settings)
            ),
            "engine_settings_create",
        )
        try:
            self._check(self.lib.litert_lm_engine_settings_set_litert_dispatch_lib_dir(settings, dispatch_dir.encode()), "set_dispatch_dir")
            self._check(self.lib.litert_lm_engine_settings_set_cache_dir(settings, cache_dir.encode()), "set_cache_dir")
            self._check(self.lib.litert_lm_engine_settings_set_max_num_tokens(settings, 4096), "set_max_num_tokens")
            self._check(self.lib.litert_lm_engine_create(settings, ctypes.byref(self.engine)), "engine_create")
        finally:
            self.lib.litert_lm_engine_settings_delete(settings)
        self.load_ms = (time.perf_counter() - t0) * 1000.0
        self._base_cache: dict[str, ctypes.c_void_p] = {}

    def _bind(self):
        L = self.lib
        L.litert_lm_get_last_error_message.restype = ctypes.c_char_p
        L.litert_lm_get_last_error_message.argtypes = []
        L.litert_lm_input_data_create.restype = ctypes.c_int32
        L.litert_lm_input_data_create.argtypes = [ctypes.c_int32, ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_input_data_delete.restype = ctypes.c_int32
        L.litert_lm_input_data_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_engine_settings_create.restype = ctypes.c_int32
        L.litert_lm_engine_settings_create.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_engine_settings_delete.restype = ctypes.c_int32
        L.litert_lm_engine_settings_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_engine_settings_set_max_num_tokens.restype = ctypes.c_int32
        L.litert_lm_engine_settings_set_max_num_tokens.argtypes = [ctypes.c_void_p, ctypes.c_int32]
        L.litert_lm_engine_settings_set_litert_dispatch_lib_dir.restype = ctypes.c_int32
        L.litert_lm_engine_settings_set_litert_dispatch_lib_dir.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
        L.litert_lm_engine_settings_set_cache_dir.restype = ctypes.c_int32
        L.litert_lm_engine_settings_set_cache_dir.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
        L.litert_lm_engine_create.restype = ctypes.c_int32
        L.litert_lm_engine_create.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_engine_delete.restype = ctypes.c_int32
        L.litert_lm_engine_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_engine_create_session.restype = ctypes.c_int32
        L.litert_lm_engine_create_session.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_sampler_params_create.restype = ctypes.c_int32
        L.litert_lm_sampler_params_create.argtypes = [ctypes.c_int32, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_sampler_params_delete.restype = ctypes.c_int32
        L.litert_lm_sampler_params_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_sampler_params_set_top_k.restype = ctypes.c_int32
        L.litert_lm_sampler_params_set_top_k.argtypes = [ctypes.c_void_p, ctypes.c_int32]
        L.litert_lm_sampler_params_set_temperature.restype = ctypes.c_int32
        L.litert_lm_sampler_params_set_temperature.argtypes = [ctypes.c_void_p, ctypes.c_float]
        L.litert_lm_session_config_create.restype = ctypes.c_int32
        L.litert_lm_session_config_create.argtypes = [ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_session_config_delete.restype = ctypes.c_int32
        L.litert_lm_session_config_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_session_config_set_apply_prompt_template.restype = ctypes.c_int32
        L.litert_lm_session_config_set_apply_prompt_template.argtypes = [ctypes.c_void_p, ctypes.c_bool]
        L.litert_lm_session_config_set_sampler_params.restype = ctypes.c_int32
        L.litert_lm_session_config_set_sampler_params.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
        L.litert_lm_session_config_set_max_output_tokens.restype = ctypes.c_int32
        L.litert_lm_session_config_set_max_output_tokens.argtypes = [ctypes.c_void_p, ctypes.c_int32]
        L.litert_lm_session_delete.restype = ctypes.c_int32
        L.litert_lm_session_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_session_clone.restype = ctypes.c_int32
        L.litert_lm_session_clone.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_session_run_prefill.restype = ctypes.c_int32
        L.litert_lm_session_run_prefill.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p), ctypes.c_size_t]
        L.litert_lm_session_run_text_scoring.restype = ctypes.c_int32
        L.litert_lm_session_run_text_scoring.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_char_p), ctypes.c_size_t, ctypes.c_bool, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_responses_delete.restype = ctypes.c_int32
        L.litert_lm_responses_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_responses_get_num_candidates.restype = ctypes.c_int32
        L.litert_lm_responses_get_num_candidates.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t)]
        L.litert_lm_responses_has_score_at.restype = ctypes.c_int32
        L.litert_lm_responses_has_score_at.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_bool)]
        L.litert_lm_responses_get_score_at.restype = ctypes.c_int32
        L.litert_lm_responses_get_score_at.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_float)]
        L.litert_lm_thinking_config_create.restype = ctypes.c_int32
        L.litert_lm_thinking_config_create.argtypes = [ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_thinking_config_delete.restype = ctypes.c_int32
        L.litert_lm_thinking_config_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_thinking_config_set_enable_thinking.restype = ctypes.c_int32
        L.litert_lm_thinking_config_set_enable_thinking.argtypes = [ctypes.c_void_p, ctypes.c_bool]
        L.litert_lm_thinking_config_set_thinking_token_budget.restype = ctypes.c_int32
        L.litert_lm_thinking_config_set_thinking_token_budget.argtypes = [ctypes.c_void_p, ctypes.c_int32]
        L.litert_lm_conversation_config_create.restype = ctypes.c_int32
        L.litert_lm_conversation_config_create.argtypes = [ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_conversation_config_delete.restype = ctypes.c_int32
        L.litert_lm_conversation_config_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_conversation_config_set_session_config.restype = ctypes.c_int32
        L.litert_lm_conversation_config_set_session_config.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
        L.litert_lm_conversation_config_set_thinking_config.restype = ctypes.c_int32
        L.litert_lm_conversation_config_set_thinking_config.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
        L.litert_lm_conversation_create.restype = ctypes.c_int32
        L.litert_lm_conversation_create.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_conversation_delete.restype = ctypes.c_int32
        L.litert_lm_conversation_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_conversation_send_message_stream.restype = ctypes.c_int32
        L.litert_lm_conversation_send_message_stream.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p, STREAM_CB, ctypes.c_void_p]
        L.litert_lm_conversation_optional_args_create.restype = ctypes.c_int32
        L.litert_lm_conversation_optional_args_create.argtypes = [ctypes.POINTER(ctypes.c_void_p)]
        L.litert_lm_conversation_optional_args_delete.restype = ctypes.c_int32
        L.litert_lm_conversation_optional_args_delete.argtypes = [ctypes.c_void_p]
        L.litert_lm_conversation_optional_args_set_max_output_tokens.restype = ctypes.c_int32
        L.litert_lm_conversation_optional_args_set_max_output_tokens.argtypes = [ctypes.c_void_p, ctypes.c_int32]
        L.litert_lm_stream_chunk_get_text.restype = ctypes.c_int32
        L.litert_lm_stream_chunk_get_text.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_char_p)]
        L.litert_lm_stream_chunk_is_final.restype = ctypes.c_int32
        L.litert_lm_stream_chunk_is_final.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_bool)]
        L.litert_lm_stream_chunk_get_error.restype = ctypes.c_int32
        L.litert_lm_stream_chunk_get_error.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_char_p)]
        L.litert_lm_stream_chunk_get_status_code.restype = ctypes.c_int32
        L.litert_lm_stream_chunk_get_status_code.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_int32)]

    def _check(self, status: int, fn: str):
        if status != 0:
            msg_p = self.lib.litert_lm_get_last_error_message()
            raise RuntimeError(f"{fn} returned status {status}: {msg_p.decode('utf-8', 'replace') if msg_p else ''}")

    def _create_session(self):
        sampler, cfg, sess = ctypes.c_void_p(), ctypes.c_void_p(), ctypes.c_void_p()
        self._check(self.lib.litert_lm_sampler_params_create(0, ctypes.byref(sampler)), "sampler_create")
        self._check(self.lib.litert_lm_sampler_params_set_top_k(sampler, 1), "sampler_top_k")
        self._check(self.lib.litert_lm_sampler_params_set_temperature(sampler, 0.0), "sampler_temp")
        self._check(self.lib.litert_lm_session_config_create(ctypes.byref(cfg)), "session_cfg_create")
        try:
            self._check(self.lib.litert_lm_session_config_set_apply_prompt_template(cfg, False), "set_apply_tpl")
            self._check(self.lib.litert_lm_session_config_set_sampler_params(cfg, sampler), "set_sampler")
            self._check(self.lib.litert_lm_session_config_set_max_output_tokens(cfg, 1), "set_max_out")
            self._check(self.lib.litert_lm_engine_create_session(self.engine, cfg, ctypes.byref(sess)), "create_session")
        finally:
            self.lib.litert_lm_session_config_delete(cfg)
            self.lib.litert_lm_sampler_params_delete(sampler)
        return sess

    def _prefill(self, sess, text: str):
        b = text.encode("utf-8")
        buf = ctypes.create_string_buffer(b, len(b))
        data = ctypes.c_void_p()
        self._check(self.lib.litert_lm_input_data_create(0, buf, len(b), ctypes.byref(data)), "input_data_create")
        try:
            arr = (ctypes.c_void_p * 1)(data)
            self._check(self.lib.litert_lm_session_run_prefill(sess, arr, 1), "session_run_prefill")
        finally:
            self.lib.litert_lm_input_data_delete(data)

    def score_with_prefix_clone(self, prefix_str: str, suffix: str, targets: list[str]):
        t_all = time.perf_counter()
        sess = self._base_cache.get(prefix_str)
        if sess is None:
            if len(self._base_cache) >= 16:
                old_k, old_s = next(iter(self._base_cache.items()))
                del self._base_cache[old_k]
                self.lib.litert_lm_session_delete(old_s)
            sess = self._create_session()
            self._prefill(sess, prefix_str)
            self._base_cache[prefix_str] = sess
        cloned = ctypes.c_void_p()
        self._check(self.lib.litert_lm_session_clone(sess, ctypes.byref(cloned)), "session_clone")
        try:
            t0 = time.perf_counter()
            self._prefill(cloned, suffix)
            c_targets = (ctypes.c_char_p * len(targets))(*[t.encode("utf-8") for t in targets])
            resp = ctypes.c_void_p()
            self._check(self.lib.litert_lm_session_run_text_scoring(cloned, c_targets, len(targets), False, ctypes.byref(resp)), "text_scoring")
            try:
                cnt = ctypes.c_size_t(0)
                self._check(self.lib.litert_lm_responses_get_num_candidates(resp, ctypes.byref(cnt)), "get_num_cand")
                scores = []
                for i in range(cnt.value):
                    has = ctypes.c_bool(False)
                    self._check(self.lib.litert_lm_responses_has_score_at(resp, i, ctypes.byref(has)), "has_score_at")
                    if has.value:
                        sc = ctypes.c_float(0.0)
                        self._check(self.lib.litert_lm_responses_get_score_at(resp, i, ctypes.byref(sc)), "get_score_at")
                        scores.append(float(sc.value))
                    else:
                        scores.append(float("-inf"))
            finally:
                self.lib.litert_lm_responses_delete(resp)
            ms = (time.perf_counter() - t0) * 1000.0
            best_i = max(range(len(scores)), key=lambda k: scores[k])
            return targets[best_i], scores, ms, (time.perf_counter() - t_all) * 1000.0
        finally:
            self.lib.litert_lm_session_delete(cloned)

    def converse(self, msg_json: str, max_output_tokens: int) -> tuple[str, float]:
        thinking, sampler, sess_cfg, conv_cfg, conv, opt = (ctypes.c_void_p() for _ in range(6))
        self._check(self.lib.litert_lm_thinking_config_create(ctypes.byref(thinking)), "thinking_create")
        self._check(self.lib.litert_lm_sampler_params_create(0, ctypes.byref(sampler)), "sampler_create")
        self._check(self.lib.litert_lm_session_config_create(ctypes.byref(sess_cfg)), "sess_cfg_create")
        self._check(self.lib.litert_lm_conversation_config_create(ctypes.byref(conv_cfg)), "conv_cfg_create")
        try:
            self._check(self.lib.litert_lm_thinking_config_set_enable_thinking(thinking, False), "set_thinking")
            self._check(self.lib.litert_lm_thinking_config_set_thinking_token_budget(thinking, 0), "set_budget")
            self._check(self.lib.litert_lm_sampler_params_set_top_k(sampler, 1), "set_top_k")
            self._check(self.lib.litert_lm_sampler_params_set_temperature(sampler, 0.0), "set_temp")
            self._check(self.lib.litert_lm_session_config_set_sampler_params(sess_cfg, sampler), "set_sampler")
            self._check(self.lib.litert_lm_session_config_set_max_output_tokens(sess_cfg, max_output_tokens), "set_max_out")
            self._check(self.lib.litert_lm_conversation_config_set_session_config(conv_cfg, sess_cfg), "set_sess_cfg")
            self._check(self.lib.litert_lm_conversation_config_set_thinking_config(conv_cfg, thinking), "set_thinking_cfg")
            self._check(self.lib.litert_lm_conversation_create(self.engine, conv_cfg, ctypes.byref(conv)), "conv_create")
        finally:
            self.lib.litert_lm_conversation_config_delete(conv_cfg)
            self.lib.litert_lm_session_config_delete(sess_cfg)
            self.lib.litert_lm_sampler_params_delete(sampler)
            self.lib.litert_lm_thinking_config_delete(thinking)

        cond = threading.Condition()
        events = []

        def _cb(_ud, chunk):
            if not chunk:
                return
            err_p = ctypes.c_char_p()
            if self.lib.litert_lm_stream_chunk_get_error(chunk, ctypes.byref(err_p)) == 0 and err_p.value:
                code = ctypes.c_int32(0)
                self.lib.litert_lm_stream_chunk_get_status_code(chunk, ctypes.byref(code))
                with cond:
                    events.append(("err", code.value, err_p.value.decode("utf-8", "replace")))
                    cond.notify()
                return
            txt_p = ctypes.c_char_p()
            self.lib.litert_lm_stream_chunk_get_text(chunk, ctypes.byref(txt_p))
            fin = ctypes.c_bool(False)
            self.lib.litert_lm_stream_chunk_is_final(chunk, ctypes.byref(fin))
            with cond:
                events.append(("txt", txt_p.value.decode("utf-8", "replace") if txt_p.value else "", fin.value))
                cond.notify()

        cb = STREAM_CB(_cb)
        t0 = time.perf_counter()
        try:
            self._check(self.lib.litert_lm_conversation_optional_args_create(ctypes.byref(opt)), "opt_create")
            self._check(self.lib.litert_lm_conversation_optional_args_set_max_output_tokens(opt, max_output_tokens), "opt_max")
            self._check(self.lib.litert_lm_conversation_send_message_stream(conv, msg_json.encode("utf-8"), b"{}", opt, cb, None), "send_stream")
            pieces, done = [], False
            while not done:
                with cond:
                    while not events:
                        cond.wait(timeout=30.0)
                        if not events:
                            raise TimeoutError("stream timeout after 30s")
                    ev = events.pop(0)
                if ev[0] == "err":
                    raise RuntimeError(f"stream error {ev[1]}: {ev[2]}")
                if ev[1]:
                    pieces.append(text_from_message(ev[1]))
                done = ev[2]
            return "".join(pieces).strip(), (time.perf_counter() - t0) * 1000.0
        finally:
            if opt:
                self.lib.litert_lm_conversation_optional_args_delete(opt)
            if conv:
                self.lib.litert_lm_conversation_delete(conv)

    def close(self):
        for s in list(self._base_cache.values()):
            self.lib.litert_lm_session_delete(s)
        self._base_cache.clear()
        if self.engine:
            self.lib.litert_lm_engine_delete(self.engine)
            self.engine = ctypes.c_void_p()


def split_system_user(messages):
    return (
        next((m["content"] for m in messages if m["role"] == "system"), ""),
        next((m["content"] for m in messages if m["role"] == "user"), ""),
    )


def extract_decide_targets(sys_c: str):
    return [m.group(1) for ln in sys_c.splitlines() if (m := re.match(r'^([A-Za-z])\s+AX\w+\s+"', ln))] + ["none"]


def parse_router_sys(sys_c: str):
    app_name, summary = None, ""
    for ln in sys_c.splitlines():
        if ln.startswith("Frontmost app: "):
            app_name = ln[len("Frontmost app: "):]
        elif ln.startswith("Screen: "):
            summary = ln[len("Screen: "):]
    return app_name, summary


def main():
    ap = argparse.ArgumentParser(description="Benchmark LiteRT-LM models on V3/V3.5 Glider suites")
    ap.add_argument("--model", default=DEFAULT_MODEL)
    ap.add_argument("--lib", default="")
    ap.add_argument("--dispatch-dir", default="")
    ap.add_argument("--cache-dir", default=DEFAULT_CACHE)
    ap.add_argument("--out", default=str(HERE / "reports/litert_bench.json"))
    ap.add_argument("--smoke", action="store_true")
    ap.add_argument("--resume", action="store_true")
    ap.add_argument("--skip-s2ax", action="store_true")
    args = ap.parse_args()

    lib_path = args.lib or _auto_find_lib()
    dispatch_dir = args.dispatch_dir or str(Path(lib_path).parent)
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    eng = LitertEngine(args.model, lib_path, dispatch_dir, args.cache_dir)
    print(f"[INIT] Engine ready in {eng.load_ms:.1f} ms ({args.model})", flush=True)

    try:
        if args.smoke:
            pref = prefix_text('A AXButton "Search"\nB AXMinimizeButton "Minimize"')
            pred, sc, ms, _ = eng.score_with_prefix_clone(pref, suffix_text("minimize window"), ["A", "B", "none"])
            print(f"[SMOKE] decide -> {pred} ({ms:.1f} ms) scores={[round(x, 2) for x in sc]}")
            raw_d, dms = eng.converse(text_message(decompose_prompt_text("导出我收藏的表格")), 48)
            print(f"[SMOKE] decompose -> {raw_d!r} ({dms:.1f} ms)")
            return

        rep = json.loads(out_path.read_text(encoding="utf-8")) if (args.resume and out_path.exists()) else {
            "model": Path(args.model).name,
            "model_bytes": os.path.getsize(args.model),
            "load_ms": round(eng.load_ms, 1),
            "results": {},
            "samples": {},
        }
        save = lambda: out_path.write_text(json.dumps(rep, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        use_letters = bool(rep["results"].get("glider_route", {}).get("use_letters", False))
        g_dec, g_rt, g_dp, g_vf = _build_bilingual_split("test", seed=143)

        if "glider_decide" not in rep["results"]:
            hit, lats = 0, []
            for r in g_dec:
                sys_c, usr_c = split_system_user(r["messages"])
                pred, _, ms, _ = eng.score_with_prefix_clone(f"<|turn>system\n{sys_c}<turn|>\n<|turn>user\n", suffix_text(usr_c), extract_decide_targets(sys_c))
                hit += int(pred == r["answer"]); lats.append(ms)
            rep["results"]["glider_decide"] = {"n": len(g_dec), "hit": hit, "acc": round(hit / len(g_dec), 4), "p50_ms": round(statistics.median(lats), 1)}
            save()

        if "glider_route" not in rep["results"]:
            hit, lats = 0, []
            for r in g_rt:
                sys_c, usr_c = split_system_user(r["messages"])
                app_name, summary = parse_router_sys(sys_c)
                while True:
                    targets = [ROUTE_LETTERS[x] for x in ROUTE_ORDER] if use_letters else list(ROUTE_ORDER)
                    try:
                        pred_t, _, ms, _ = eng.score_with_prefix_clone(router_prefix_text(app_name, summary, use_letters), suffix_text(usr_c), targets)
                        break
                    except RuntimeError:
                        if use_letters:
                            raise
                        use_letters = True
                pred = {v: k for k, v in ROUTE_LETTERS.items()}[pred_t] if use_letters else pred_t
                hit += int(pred == r["answer"]); lats.append(ms)
            rep["results"]["glider_route"] = {"n": len(g_rt), "hit": hit, "acc": round(hit / len(g_rt), 4), "use_letters": use_letters, "p50_ms": round(statistics.median(lats), 1)}
            save()

        if "glider_verify" not in rep["results"]:
            hit, lats = 0, []
            for r in g_vf:
                sys_c, usr_c = split_system_user(r["messages"])
                pred, _, ms, _ = eng.score_with_prefix_clone(f"<|turn>system\n{sys_c}<turn|>\n<|turn>user\n", suffix_text(usr_c), ["yes", "no"])
                hit += int(pred == r["answer"]); lats.append(ms)
            rep["results"]["glider_verify"] = {"n": len(g_vf), "hit": hit, "acc": round(hit / len(g_vf), 4), "p50_ms": round(statistics.median(lats), 1)}
            save()

        if "glider_decompose" not in rep["results"]:
            hit, lats, zh_h, zh_n, en_h, en_n = 0, [], 0, 0, 0, 0
            for r in g_dp:
                raw, ms = eng.converse(text_message(decompose_prompt_text(r["task"])), 48)
                ok = bool(parse_decomposed_steps(raw, r["task"])) and parse_decomposed_steps(raw, r["task"]) == parse_decomposed_steps(r["answer"], r["task"])
                hit += int(ok); lats.append(ms)
                if r["lang"] == "zh":
                    zh_n += 1; zh_h += int(ok)
                else:
                    en_n += 1; en_h += int(ok)
            rep["results"]["glider_decompose"] = {"n": len(g_dp), "hit": hit, "acc": round(hit / len(g_dp), 4), "zh_hit": zh_h, "zh_n": zh_n, "en_hit": en_h, "en_n": en_n, "p50_ms": round(statistics.median(lats), 1)}
            save()

        if "b4_ood_zh_en" not in rep["results"]:
            ok_n = 0
            for kind, _lang, task in B4_OOD_ZH_EN:
                if kind == "decompose":
                    raw, _ = eng.converse(text_message(decompose_prompt_text(task)), 48)
                    ok_n += int(bool(parse_decomposed_steps(raw, task)))
                else:
                    targets = [ROUTE_LETTERS[x] for x in ROUTE_ORDER] if use_letters else list(ROUTE_ORDER)
                    pred_t, _, _, _ = eng.score_with_prefix_clone(router_prefix_text("System", "", use_letters), suffix_text(task), targets)
                    pred = {v: k for k, v in ROUTE_LETTERS.items()}[pred_t] if use_letters else pred_t
                    ok_n += int(pred == B4_ROUTE_GOLD[task])
            rep["results"]["b4_ood_zh_en"] = {"n": len(B4_OOD_ZH_EN), "hit": ok_n, "acc": round(ok_n / len(B4_OOD_ZH_EN), 4)}
            save()

        ground_test = None
        if not args.skip_s2ax and ("s2ax_ax_decide" not in rep["results"] or "s2ax_ground" not in rep["results"]):
            _, ground_test, _, ax_test, _ = build_real_screen2ax_splits(seed=42)
            if "s2ax_ax_decide" not in rep["results"]:
                ph = pn = nh = nn = fp = 0; lats = []
                for r in ax_test:
                    sys_c, usr_c = split_system_user(r["messages"])
                    pred, _, ms, _ = eng.score_with_prefix_clone(f"<|turn>system\n{sys_c}<turn|>\n<|turn>user\n", suffix_text(usr_c), extract_decide_targets(sys_c))
                    lats.append(ms)
                    if r["answer"] == "none":
                        nn += 1; ok = (pred == "none"); nh += int(ok); fp += int(not ok)
                    else:
                        pn += 1; ph += int(pred == r["answer"])
                rep["results"]["s2ax_ax_decide"] = {"n": pn + nn, "hit": ph + nh, "acc": round((ph + nh) / (pn + nn), 4), "pos_hit": ph, "pos_n": pn, "none_hit": nh, "none_n": nn, "false_positive": fp, "p50_ms": round(statistics.median(lats), 1)}
                save()

        if "screenspot_macos" not in rep["results"] or "screenspot_windows" not in rep["results"]:
            ss_data = load_screenspot_v2()
            with tempfile.TemporaryDirectory(prefix="glider_ss_") as td:
                for plat in ("macos", "windows"):
                    if f"screenspot_{plat}" in rep["results"]:
                        continue
                    rows = ss_data[plat]
                    ah = th = ih = tn = inn = parsed = 0; lats = []
                    for idx, r in enumerate(rows):
                        p = os.path.join(td, f"{plat}_{idx}.png")
                        r["image"].save(p)
                        raw, ms = eng.converse(ground_message(p, r["instruction"]), 40)
                        pt = ground_point(raw)
                        ok = point_in_box(pt, r["box_norm"])
                        parsed += int(pt is not None); ah += int(ok); lats.append(ms)
                        if r["data_type"] == "icon":
                            inn += 1; ih += int(ok)
                        else:
                            tn += 1; th += int(ok)
                    rep["results"][f"screenspot_{plat}"] = {"n": len(rows), "hit": ah, "acc": round(ah / len(rows), 4), "text_hit": th, "text_n": tn, "icon_hit": ih, "icon_n": inn, "parse_rate": round(parsed / len(rows), 4), "p50_ms": round(statistics.median(lats), 1)}
                    save()

        if not args.skip_s2ax and "s2ax_ground" not in rep["results"] and ground_test is not None:
            with tempfile.TemporaryDirectory(prefix="glider_s2ax_") as td:
                hits = parsed = 0; lats = []
                for idx, r in enumerate(ground_test):
                    p = os.path.join(td, f"g_{idx}.png")
                    r["image"].save(p)
                    raw, ms = eng.converse(ground_message(p, r["target"]), 40)
                    pt = ground_point(raw)
                    hits += int(point_in_box(pt, r["box_norm"])); parsed += int(pt is not None); lats.append(ms)
                rep["results"]["s2ax_ground"] = {"n": len(ground_test), "hit": hits, "acc": round(hits / len(ground_test), 4), "parse_rate": round(parsed / len(ground_test), 4), "p50_ms": round(statistics.median(lats), 1)}
                save()

        print(json.dumps(rep["results"], ensure_ascii=False, indent=2))
    finally:
        eng.close()


if __name__ == "__main__":
    main()
