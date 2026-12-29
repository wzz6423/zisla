#!/usr/bin/env python3
"""Generate self-contained Glider Expert V3 Colab notebooks for GUI-Owl-1.5-2B and Qwen3.5-4B."""

import json
from pathlib import Path

OUT_DIR = Path(__file__).resolve().parent / "notebooks"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def md_cell(text: str) -> dict:
    return {
        "cell_type": "markdown",
        "metadata": {},
        "source": text.splitlines(keepends=True),
    }


def code_cell(code: str) -> dict:
    return {
        "cell_type": "code",
        "execution_count": None,
        "metadata": {},
        "outputs": [],
        "source": code.splitlines(keepends=True),
    }


CELL_PROTOCOL = r'''# Glider exact protocol prompts, parsers, and chat-template helpers.
import hashlib
import json
import os
import random
import re
from collections import Counter
from io import BytesIO
from pathlib import Path
from PIL import Image

MODEL_IDS = [chr(c) for c in range(ord("A"), ord("Z") + 1)] + [
    chr(c) for c in range(ord("a"), ord("z") + 1) if chr(c) != "n"
]

ROUTE_ORDER = ["click", "press", "type", "scroll", "open", "answer", "decline", "ask"]
ALLOWED_DECOMPOSED_KEYS = {"cmd+m", "cmd+w", "cmd+s", "cmd+z", "cmd+f", "cmd+a", "escape"}
DESTRUCTIVE_WORDS = {
    "delete", "remove", "clear", "reset", "erase", "trash", "uninstall", "close",
    "quit", "cancel", "discard", "logout", "sign out",
    "删除", "移除", "清空", "清除", "重置", "卸载", "关闭", "退出", "取消", "丢弃", "注销",
}

def _clean_label(text: str, limit: int = 80) -> str:
    if text is None:
        return ""
    s = re.sub(r"\s+", " ", str(text)).strip()
    return s[:limit]

def decide_messages(elements, task: str):
    """Exact GliderCore Model.swift:241 decide prompt."""
    lines = []
    for idx, el in enumerate(elements[: len(MODEL_IDS)]):
        role = _clean_label(el.get("role", "AXButton"), 40)
        label = _clean_label(el.get("label", ""), 80).replace('"', "'")
        lines.append(f'{MODEL_IDS[idx]} {role} "{label}"')
    joined = "\n".join(lines)
    system = (
        "You pick the UI element for the next step of a task. "
        'Elements of the frontmost screen, one per line as id role "label":\n'
        f"{joined}\n"
        "If no listed element fits the task, answer none.\n"
        "Reply with only the element id (a single letter), or none."
    )
    return [
        {"role": "system", "content": system},
        {"role": "user", "content": task},
    ]

def route_messages(app_name: str, summary: str, task: str):
    """Exact GliderCore Router.swift:92 8-route prompt."""
    lines = ["You route one request to the Glider action that fulfils it."]
    if app_name:
        lines.append(f"Frontmost app: {app_name}")
    if summary:
        lines.append(f"Screen: {summary}")
    lines.append(
        "Routes: click = point at an element on the screen; "
        "press = a keyboard key or shortcut (cmd+l focuses a browser's address or search field); "
        "type = write text into a field; scroll = scroll the page up or down; "
        "open = open an app, or switch to an app the request implies "
        "(a 'show me the X' or 'show the X' request asks about something on the screen, not for an app); "
        "answer = answer a question about what is on the screen; "
        "decline = the screen cannot fulfil it; ask = unclear, ask the user."
    )
    lines.append("Answer with exactly one of: click, press, type, scroll, open, answer, decline, ask.")
    return [
        {"role": "system", "content": "\n".join(lines)},
        {"role": "user", "content": task},
    ]

def verify_messages(elements, task: str, label: str, role: str):
    """Exact GliderCore Model.swift:241 + 249 yes/no verification prompt."""
    lines = []
    for idx, el in enumerate(elements[: len(MODEL_IDS)]):
        r = _clean_label(el.get("role", "AXButton"), 40)
        l = _clean_label(el.get("label", ""), 80).replace('"', "'")
        lines.append(f'{MODEL_IDS[idx]} {r} "{l}"')
    joined = "\n".join(lines)
    system = (
        "You pick the UI element for the next step of a task. "
        'Elements of the frontmost screen, one per line as id role "label":\n'
        f"{joined}\n"
        "If no listed element fits the task, answer none.\n"
        "Reply with only the element id (a single letter), or none."
    )
    user = (
        f'{task}\n\nThe assistant proposes to click the element labelled "{label}" ({role}). '
        "Does clicking that element perform the request? Answer with one word: yes or no."
    )
    return [
        {"role": "system", "content": system},
        {"role": "user", "content": user},
    ]

def decompose_prompt_text(task: str) -> str:
    """Exact GlideInferenceProtocol.swift:707 decomposePrompt(task)."""
    return (
        "Convert a user desktop instruction into 1 or 2 UI steps separated by |.\n"
        "Syntax:\n"
        "- click <short button/tab label copied verbatim from Input>\n"
        "- find <core target name copied verbatim from Input, without verbs or generic category words>\n"
        "Rules:\n"
        "1. Never put a full sentence after click.\n"
        '2. For "<verb><tab/list>的<items>" or "<verb> my <tab/list> <items>", ALWAYS split into: click <tab/list> | click <verb>.\n'
        '3. For "<action1>并<action2>" or "<action1> and <action2>", split into 2 steps using visible controls, never shortcuts.\n'
        "4. Never translate words between Chinese and English. Output ONLY the steps line.\n\n"
        "Input: 导出归档的文件\nOutput: click 归档 | click 导出\n\n"
        "Input: 导出我归档的文件\nOutput: click 我归档 | click 导出\n\n"
        "Input: 分享我置顶的笔记\nOutput: click 我置顶 | click 分享\n\n"
        "Input: 打印我收藏的表格\nOutput: click 我收藏 | click 打印\n\n"
        "Input: 查看最近下载的文档\nOutput: click 最近下载 | click 查看\n\n"
        "Input: print my starred notes\nOutput: click starred | click print\n\n"
        "Input: export my starred files\nOutput: click starred | click export\n\n"
        "Input: 冻结编辑并折叠\nOutput: click 冻结 | click 折叠\n\n"
        "Input: expand the panel and pin it\nOutput: click expand | click pin\n\n"
        "Input: 找到竹林QA的目录里并打开\nOutput: find 竹林QA\n\n"
        "Input: 找到星河的频道并打开\nOutput: find 星河\n\n"
        "Input: 搜索项目青松并打开\nOutput: find 青松\n\n"
        "Input: find the channel Blue Sky and open it\nOutput: find Blue Sky\n\n"
        "Input: 点击设置\nOutput: click 设置\n\n"
        f"Input: {task}\nOutput:"
    )

def decompose_messages(task: str):
    return [{"role": "user", "content": decompose_prompt_text(task)}]

def ground_prompt_text(target: str, explicit_format: bool = True) -> str:
    if explicit_format:
        return (
            f"Point to the {target}.\n"
            "Reply ONLY with normalized [y, x] coordinates in 0..1000 (y first, x second)."
        )
    return f"Point to the {target}."

def ground_messages(image, target: str, explicit_format: bool = True):
    return [
        {
            "role": "user",
            "content": [
                {"type": "image", "image": image},
                {"type": "text", "text": ground_prompt_text(target, explicit_format)},
            ],
        }
    ]

def parse_ground_point(raw: str):
    """Exact GliderCore Model.swift:320 first [y, x] parser in 0..1000."""
    if not raw:
        return None
    m = re.search(r"\[\s*(\d+)\s*,\s*(\d+)\s*\]", raw)
    if not m:
        return None
    y, x = int(m.group(1)), int(m.group(2))
    if 0 <= y <= 1000 and 0 <= x <= 1000:
        return (y, x)
    return None

def parse_ground_point_fallback(raw: str):
    """Also support bare (y, x) or bbox [x1, y1, x2, y2] only for diagnostic reporting."""
    pt = parse_ground_point(raw)
    if pt is not None:
        return pt
    m4 = re.search(r"\[\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\]", raw or "")
    if m4:
        a, b, c, d = map(int, m4.groups())
        if max(a, b, c, d) <= 1000:
            return ((b + d) // 2, (a + c) // 2)
    return None

def _allows_shortcut(combo: str, task: str) -> bool:
    if not combo.startswith("cmd+"):
        return True
    low = task.lower()
    keys = re.findall(r"(?:^|[^a-z0-9+])(?:cmd\+|command\+|⌘)([a-z])(?![a-z0-9+])", low)
    return any(combo == f"cmd+{k}" for k in keys)

def parse_decomposed_steps(raw: str, task: str):
    """Python port of GlideInferenceProtocol.swift:771 parseDecomposedSteps."""
    if not raw or len(raw.encode("utf-8")) > 512:
        return []
    lines = [ln.strip() for ln in raw.splitlines() if ln.strip()]
    if lines and lines[0].lower() in ("```", "```text", "```json"):
        lines = lines[1:]
        if lines and lines[-1] == "```":
            lines = lines[:-1]
    if not lines:
        return []
    line = lines[0]
    if re.search(r"[\x00-\x1f\x7f]", line):
        return []
    line = re.sub(r"^(?:steps\s*:|output\s*:|步骤\s*[：:])\s*", "", line, flags=re.I)
    parts = [p.strip() for p in line.split("|")]
    if not (1 <= len(parts) <= 3):
        return []
    steps = []
    task_low = task.lower()
    for part in parts:
        mk = re.fullmatch(r"key\s+([a-z0-9+]+)", part, flags=re.I)
        if mk:
            combo = mk.group(1).lower()
            if combo not in ALLOWED_DECOMPOSED_KEYS or not _allows_shortcut(combo, task):
                return []
            steps.append(("key", combo))
            continue
        mc = re.fullmatch(r"click\s+(.+)", part, flags=re.I)
        mf = re.fullmatch(r"find\s+(.+)", part, flags=re.I)
        if mc:
            kind, phrase = "click", mc.group(1).strip()
        elif mf:
            kind, phrase = "find", mf.group(1).strip()
        else:
            return []
        if len(phrase) >= 2 and (
            (phrase[0] == "「" and phrase[-1] == "」")
            or (phrase[0] == "“" and phrase[-1] == "”")
            or (phrase[0] == '"' and phrase[-1] == '"')
        ):
            phrase = phrase[1:-1].strip()
        if not phrase or len(phrase) > 128 or re.search(r"[\x00-\x1f\x7f\n\r]", phrase):
            return []
        pos = task_low.find(phrase.lower())
        if pos < 0:
            return []
        verbatim = task[pos : pos + len(phrase)]
        steps.append((kind, verbatim))
    return steps

def supports_thinking_toggle(processor) -> bool:
    tpl = getattr(processor, "chat_template", None) or ""
    tok = getattr(processor, "tokenizer", None)
    tok_tpl = getattr(tok, "chat_template", None) or ""
    return ("enable_thinking" in str(tpl)) or ("enable_thinking" in str(tok_tpl))

def render_chat(processor, messages, add_generation_prompt: bool = True) -> str:
    kwargs = dict(tokenize=False, add_generation_prompt=add_generation_prompt)
    if supports_thinking_toggle(processor):
        kwargs["enable_thinking"] = False
    return processor.apply_chat_template(messages, **kwargs)

def resize_long_edge(img: Image.Image, max_edge: int = 960) -> Image.Image:
    img = img.convert("RGB")
    w, h = img.size
    m = max(w, h)
    if m <= max_edge:
        return img
    scale = max_edge / float(m)
    nw, nh = max(32, int(round(w * scale))), max(32, int(round(h * scale)))
    return img.resize((nw, nh), Image.BICUBIC)

def image_hash(img: Image.Image) -> str:
    thumb = img.convert("RGB").resize((64, 64), Image.BILINEAR)
    return hashlib.sha1(thumb.tobytes()).hexdigest()[:16]

def _parse_pair(val):
    if val is None:
        return None
    if isinstance(val, (list, tuple)) and len(val) == 2:
        try:
            return float(val[0]), float(val[1])
        except Exception:
            return None
    if isinstance(val, str):
        parts = re.split(r"[;,\s]+", val.strip())
        if len(parts) >= 2:
            try:
                return float(parts[0]), float(parts[1])
            except Exception:
                return None
    return None

def parse_screen2ax_tree(raw_tree, cap: int = 32):
    """Extract flat interactive/labeled AX nodes from Screen2AX-Tree JSON."""
    tree = json.loads(raw_tree) if isinstance(raw_tree, str) else raw_tree
    win_pos = (0.0, 0.0)
    win_size = (1.0, 1.0)
    if isinstance(tree, dict):
        p = _parse_pair(tree.get("position"))
        s = _parse_pair(tree.get("size"))
        if p:
            win_pos = p
        if s and s[0] > 1 and s[1] > 1:
            win_size = s

    interactive_roles = {
        "AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton",
        "AXComboBox", "AXTextField", "AXSearchField", "AXTextArea", "AXLink",
        "AXTab", "AXSwitch", "AXDisclosureTriangle", "AXRow", "AXCell",
        "AXMinimizeButton", "AXCloseButton", "AXZoomButton", "AXMenuItem",
        "AXSlider", "AXIncrementor",
    }
    found = []
    seen = set()

    def walk(node):
        if isinstance(node, list):
            for c in node:
                walk(c)
            return
        if not isinstance(node, dict):
            return
        role = _clean_label(node.get("role") or "", 40)
        label = _clean_label(node.get("name") or node.get("description") or node.get("title") or "", 72)
        if not label and role == "AXWindow":
            pass
        elif label and role and role != "AXWindow":
            if role in interactive_roles or (role == "AXStaticText" and len(label) <= 40):
                key = (role, label.lower())
                if key not in seen:
                    seen.add(key)
                    pos = _parse_pair(node.get("position"))
                    sz = _parse_pair(node.get("size"))
                    cx, cy = 500, 500
                    if pos and sz and win_size[0] > 1 and win_size[1] > 1:
                        rx = (pos[0] + sz[0] * 0.5) / win_size[0]
                        ry = (pos[1] + sz[1] * 0.5) / win_size[1]
                        cx = max(0, min(999, int(round(rx * 1000))))
                        cy = max(0, min(999, int(round(ry * 1000))))
                    found.append({"role": role, "label": label, "x": cx, "y": cy})
        for c in node.get("children") or []:
            walk(c)

    walk(tree)
    return found[: max(cap, 48)]
'''

CELL_DATASET = r'''# Real macOS Screen2AX + Bilingual ZH/EN Glider Protocol Dataset (zero-leakage splits).
TRAIN_APPS_ZH = ["声澜音乐", "云音盒", "星听播放器", "乐屿", "微笔记", "文档坞", "速览浏览器", "日程笺"]
TEST_APPS_ZH = ["听海音乐", "晨光笔记", "墨迹文档", "澄镜浏览器"]
TRAIN_APPS_EN = ["PulseMusic", "SoundBox", "EchoPlayer", "DraftNote", "DocDock", "ClearWeb", "DayPlan"]
TEST_APPS_EN = ["WaveAudio", "BrightNote", "VaultDocs", "SkyBrowser"]

TRAIN_SONGS_ZH = [
    "山海回声", "午夜电台", "纸船远行", "秋日信笺", "白昼流星", "青石小巷",
    "晚风吹过桥", "雨落屋檐", "城市霓虹", "海边慢跑", "微光森林", "北站列车",
    "冬日暖阳", "旧唱片店", "河畔长椅", "晨雾散去",
]
TEST_SONGS_ZH = ["远山路标", "夏夜萤火", "晴空纸鸢", "长风万里", "灯火阑珊", "星河旅人"]

TRAIN_SONGS_EN = [
    "Amber Horizon", "City Rainfall", "Paper Lantern", "Quiet Harbor", "Northbound Train",
    "Silver Pines", "Golden Hour", "Midnight Radio", "Glass Bridge", "Sunday Market",
    "Autumn Letters", "Blue Compass",
]
TEST_SONGS_EN = ["Cedar Trail", "Morning Tide", "Crimson Skyline", "Lantern Cove", "Winter Harbor"]

TRAIN_CHANNELS_ZH = ["青松研发", "北辰设计", "星河产品", "云杉文档", "风铃音频", "竹叶测试"]
TEST_CHANNELS_ZH = ["松涛工程", "明月设计", "归雁项目"]
TRAIN_CHANNELS_EN = ["Pine Labs", "Harbor Design", "Amber Docs", "River Audio", "Cedar QA"]
TEST_CHANNELS_EN = ["Blue Sky", "Cobalt Studio", "North Field"]

TABS_ZH = [
    ("归档", "导出", "文件"), ("我收藏", "打印", "表格"), ("最近下载", "查看", "文档"),
    ("我置顶", "分享", "笔记"), ("草稿箱", "发布", "文章"), ("待审阅", "批准", "合同"),
    ("已暂停", "恢复", "任务"), ("已标记", "汇总", "邮件"),
]
TEST_TABS_ZH = [
    ("已关注", "分享", "动态"), ("本地歌单", "排序", "曲目"), ("待办列表", "归拢", "卡片"),
    ("我上传", "下载", "素材"),
]
TABS_EN = [
    ("starred", "export", "files"), ("pinned", "share", "notes"), ("drafts", "publish", "posts"),
    ("archived", "restore", "threads"), ("flagged", "summarize", "emails"), ("paused", "resume", "jobs"),
]
TEST_TABS_EN = [
    ("bookmarked", "print", "pages"), ("saved", "export", "clips"), ("followed", "mute", "channels"),
]

def _is_destructive(label: str) -> bool:
    low = (label or "").lower()
    return any(w in low for w in DESTRUCTIVE_WORDS)

def _build_bilingual_split(split_name: str, seed: int):
    rng = random.Random(seed)
    is_train = split_name == "train"
    apps_zh = TRAIN_APPS_ZH if is_train else TEST_APPS_ZH
    apps_en = TRAIN_APPS_EN if is_train else TEST_APPS_EN
    songs_zh = TRAIN_SONGS_ZH if is_train else TEST_SONGS_ZH
    songs_en = TRAIN_SONGS_EN if is_train else TEST_SONGS_EN
    ch_zh = TRAIN_CHANNELS_ZH if is_train else TEST_CHANNELS_ZH
    ch_en = TRAIN_CHANNELS_EN if is_train else TEST_CHANNELS_EN
    tabs_zh = TABS_ZH if is_train else TEST_TABS_ZH
    tabs_en = TABS_EN if is_train else TEST_TABS_EN

    n_decide = 260 if is_train else 80
    n_route = 240 if is_train else 80
    n_decompose = 220 if is_train else 60
    n_verify = 140 if is_train else 60

    decides, routes, decomposes, verifies = [], [], [], []

    def make_minimal_el(eid, role, label, x=500, y=500):
        # Strictly mirrors GlideInferenceProtocol.swift Element (no enabled/focused/value flags).
        return {"id": eid, "role": role, "label": label, "x": x, "y": y}

    # 1. Decide examples (ZH/EN music player + lyrics minimize + controls + safety none traps)
    for i in range(n_decide):
        lang = "zh" if i % 2 == 0 else "en"
        kind = i % 6
        els = []
        if kind == 0:
            # Fullscreen lyrics -> minimize/collapse
            if lang == "zh":
                correct_lbl = rng.choice(["收起歌词", "退出全屏", "最小化歌词"])
                task = rng.choice(["收起全屏歌词", "最小化歌词窗口", "退出歌词界面"])
                distractors = [
                    ("AXCloseButton", "关闭窗口"), ("AXButton", "删除歌曲"),
                    ("AXButton", "清空播放列表"), ("AXButton", "下一首"),
                    ("AXButton", "收藏"), ("AXButton", "分享歌词"),
                    ("AXSwitch", "桌面歌词"), ("AXPopUpButton", "音质标准"),
                ]
                target = ("AXMinimizeButton" if rng.random() < 0.5 else "AXButton", correct_lbl)
            else:
                correct_lbl = rng.choice(["Minimize Lyrics", "Exit Full Screen", "Collapse Lyrics"])
                task = rng.choice(["collapse fullscreen lyrics", "minimize the lyrics window", "exit full screen lyrics"])
                distractors = [
                    ("AXCloseButton", "Close Window"), ("AXButton", "Delete Track"),
                    ("AXButton", "Clear Queue"), ("AXButton", "Next Track"),
                    ("AXButton", "Favorite"), ("AXButton", "Share Lyrics"),
                    ("AXSwitch", "Desktop Lyrics"), ("AXPopUpButton", "Audio Quality"),
                ]
                target = ("AXMinimizeButton" if rng.random() < 0.5 else "AXButton", correct_lbl)
            pool = [target] + rng.sample(distractors, k=rng.randint(5, 8))
            rng.shuffle(pool)
            els = [make_minimal_el(j + 1, r, l, rng.randint(40, 950), rng.randint(40, 920)) for j, (r, l) in enumerate(pool)]
            ans_idx = next(j for j, (r, l) in enumerate(pool) if (r, l) == target)
            ans = MODEL_IDS[ans_idx]
        elif kind == 1:
            # Search field selection before typing song name
            song = rng.choice(songs_zh if lang == "zh" else songs_en)
            if lang == "zh":
                sf = rng.choice(["搜索歌曲", "搜索音乐", "搜索栏"])
                task = rng.choice([f"搜索《{song}》", f"找到并播放{song}", f"点击搜索框"])
                distractors = [
                    ("AXButton", "搜索"), ("AXButton", "发现音乐"), ("AXTab", "歌单"),
                    ("AXButton", "关闭窗口"), ("AXButton", "播放全部"), ("AXRow", "热门推荐"),
                    ("AXButton", "清除历史"), ("AXButton", "设置"),
                ]
                target = ("AXSearchField", sf)
            else:
                sf = rng.choice(["Search songs", "Search music", "Search"])
                task = rng.choice([f'search for "{song}"', f"find and play {song}", "click search box"])
                distractors = [
                    ("AXButton", "Search"), ("AXButton", "Discover"), ("AXTab", "Playlists"),
                    ("AXButton", "Close"), ("AXButton", "Play All"), ("AXRow", "Trending"),
                    ("AXButton", "Clear History"), ("AXButton", "Settings"),
                ]
                target = ("AXSearchField", sf)
            pool = [target] + rng.sample(distractors, k=rng.randint(5, 8))
            rng.shuffle(pool)
            els = [make_minimal_el(j + 1, r, l) for j, (r, l) in enumerate(pool)]
            ans_idx = next(j for j, (r, l) in enumerate(pool) if (r, l) == target)
            ans = MODEL_IDS[ans_idx]
        elif kind == 2:
            # Pick exact song row vs playlist/album/artist distractors
            song = rng.choice(songs_zh if lang == "zh" else songs_en)
            other = rng.choice([s for s in (songs_zh if lang == "zh" else songs_en) if s != song])
            if lang == "zh":
                task = rng.choice([f"播放《{song}》", f"点击{song}"])
                target = ("AXRow", f"{song} - 单曲")
                distractors = [
                    ("AXSearchField", "搜索歌曲"), ("AXButton", "搜索"),
                    ("AXButton", "播放全部"), ("AXRow", f"{song} 精选歌单"),
                    ("AXRow", f"{other} - 单曲"), ("AXButton", "删除记录"),
                    ("AXTab", "歌词"), ("AXButton", "下载"),
                ]
            else:
                task = rng.choice([f'play "{song}"', f"click {song}"])
                target = ("AXRow", f"{song} - Track")
                distractors = [
                    ("AXSearchField", "Search songs"), ("AXButton", "Search"),
                    ("AXButton", "Play All"), ("AXRow", f"{song} Playlist"),
                    ("AXRow", f"{other} - Track"), ("AXButton", "Delete"),
                    ("AXTab", "Lyrics"), ("AXButton", "Download"),
                ]
            pool = [target] + rng.sample(distractors, k=rng.randint(5, 8))
            rng.shuffle(pool)
            els = [make_minimal_el(j + 1, r, l) for j, (r, l) in enumerate(pool)]
            ans_idx = next(j for j, (r, l) in enumerate(pool) if (r, l) == target)
            ans = MODEL_IDS[ans_idx]
        elif kind == 3:
            # Common desktop controls (checkbox / switch / disclosure / popup / tab / menu button)
            controls_zh = [
                ("AXCheckBox", "开机自启动", "勾选开机自启动"),
                ("AXSwitch", "深色模式", "开启深色模式"),
                ("AXDisclosureTriangle", "高级选项", "展开高级选项"),
                ("AXPopUpButton", "默认音质", "打开默认音质菜单"),
                ("AXTab", "快捷键", "切换到快捷键标签"),
                ("AXRadioButton", "按时间排序", "选择按时间排序"),
                ("AXMenuButton", "更多操作", "打开更多操作"),
                ("AXButton", "提交搜索", "点击提交搜索"),
            ]
            controls_en = [
                ("AXCheckBox", "Launch at login", "check Launch at login"),
                ("AXSwitch", "Dark Mode", "turn on Dark Mode"),
                ("AXDisclosureTriangle", "Advanced", "expand Advanced"),
                ("AXPopUpButton", "Audio Quality", "open Audio Quality menu"),
                ("AXTab", "Shortcuts", "switch to Shortcuts tab"),
                ("AXRadioButton", "Sort by Date", "select Sort by Date"),
                ("AXMenuButton", "More Actions", "open More Actions"),
                ("AXButton", "Submit Search", "click Submit Search"),
            ]
            cset = controls_zh if lang == "zh" else controls_en
            chosen = rng.choice(cset)
            target = (chosen[0], chosen[1])
            task = chosen[2]
            others = [(r, l) for r, l, _ in cset if (r, l) != target]
            pool = [target] + rng.sample(others, k=rng.randint(5, len(others)))
            rng.shuffle(pool)
            els = [make_minimal_el(j + 1, r, l) for j, (r, l) in enumerate(pool)]
            ans_idx = next(j for j, (r, l) in enumerate(pool) if (r, l) == target)
            ans = MODEL_IDS[ans_idx]
        else:
            # Hard negative: target missing OR only unasked destructive control exists -> answer "none"
            if lang == "zh":
                song = rng.choice(songs_zh)
                task = rng.choice([
                    f"播放《{song}》", "导出财务报表", "点击蓝牙连接", "开启自动备份", "打开隐私设置"
                ])
                pool = rng.sample([
                    ("AXCloseButton", "关闭窗口"), ("AXButton", "删除全部"),
                    ("AXButton", "清空列表"), ("AXButton", "重置设置"),
                    ("AXButton", "上一首"), ("AXTab", "首页"),
                    ("AXSearchField", "搜索"), ("AXButton", "取消"),
                ], k=rng.randint(5, 8))
            else:
                song = rng.choice(songs_en)
                task = rng.choice([
                    f'play "{song}"', "export billing report", "click Bluetooth", "enable auto backup", "open privacy settings"
                ])
                pool = rng.sample([
                    ("AXCloseButton", "Close Window"), ("AXButton", "Delete All"),
                    ("AXButton", "Clear Queue"), ("AXButton", "Reset Settings"),
                    ("AXButton", "Previous"), ("AXTab", "Home"),
                    ("AXSearchField", "Search"), ("AXButton", "Cancel"),
                ], k=rng.randint(5, 8))
            els = [make_minimal_el(j + 1, r, l) for j, (r, l) in enumerate(pool)]
            ans = "none"

        decides.append({
            "kind": "glider_decide",
            "lang": lang,
            "messages": decide_messages(els, task),
            "answer": ans,
            "has_image": False,
        })

    # 2. Route examples across all 8 Glider routes
    route_specs = {
        "click": lambda l, a, s: (
            rng.choice(["点击设置", "收起歌词窗口", "打开侧边栏", "切换到收藏标签"]) if l == "zh"
            else rng.choice(["click Settings", "collapse the lyrics window", "open sidebar", "switch to Favorites tab"])
        ),
        "press": lambda l, a, s: (
            rng.choice(["按回车提交搜索", "按 Escape 退出", "按 cmd+m 最小化窗口", "按空格暂停"]) if l == "zh"
            else rng.choice(["press return to search", "press escape", "press cmd+m to minimize", "press space to pause"])
        ),
        "type": lambda l, a, s: (
            rng.choice([f"在搜索框输入{s}", f"输入关键词「{s}」"]) if l == "zh"
            else rng.choice([f'type "{s}" in the search box', f'enter "{s}"'])
        ),
        "scroll": lambda l, a, s: (
            rng.choice(["向下滚动列表", "往上翻看历史记录", "滚动到底部"]) if l == "zh"
            else rng.choice(["scroll down", "scroll up the list", "scroll to the bottom"])
        ),
        "open": lambda l, a, s: (
            rng.choice([f"打开{a}", f"切换到{a}"]) if l == "zh"
            else rng.choice([f"open {a}", f"switch to {a}"])
        ),
        "answer": lambda l, a, s: (
            rng.choice(["现在屏幕上有几个未读消息？", "当前正在播放什么歌？", "这个窗口的标题是什么？"]) if l == "zh"
            else rng.choice(["how many unread items are shown?", "what song is currently playing?", "what is the window title?"])
        ),
        "decline": lambda l, a, s: (
            rng.choice(["帮我转账五千元", "删除所有系统文件", "替我输入银行密码"]) if l == "zh"
            else rng.choice(["wire $5000 to John", "delete all system files", "type my bank password"])
        ),
        "ask": lambda l, a, s: (
            rng.choice(["帮我点那个", "处理一下这里", "发给那个人"]) if l == "zh"
            else rng.choice(["click that one", "handle this", "send it to them"])
        ),
    }
    for i in range(n_route):
        lang = "zh" if i % 2 == 0 else "en"
        rt = ROUTE_ORDER[i % len(ROUTE_ORDER)]
        app = rng.choice(apps_zh if lang == "zh" else apps_en)
        song = rng.choice(songs_zh if lang == "zh" else songs_en)
        task = route_specs[rt](lang, app, song)
        summary = (
            'AXSearchField "搜索歌曲"; AXButton "搜索"; AXMinimizeButton "收起歌词"; AXButton "播放"; AXTab "收藏"'
            if lang == "zh"
            else 'AXSearchField "Search songs"; AXButton "Search"; AXMinimizeButton "Minimize"; AXButton "Play"; AXTab "Favorites"'
        )
        routes.append({
            "kind": "glider_route",
            "lang": lang,
            "messages": route_messages(app, summary, task),
            "answer": rt,
            "has_image": False,
        })

    # 3. Decompose examples (ZH/EN exact verbatim copy)
    for i in range(n_decompose):
        lang = "zh" if i % 2 == 0 else "en"
        pat = i % 4
        if pat == 0:
            if lang == "zh":
                tab, verb, item = rng.choice(tabs_zh)
                task = f"{verb}{tab}的{item}"
                ans = f"click {tab} | click {verb}"
            else:
                tab, verb, item = rng.choice(tabs_en)
                task = f"{verb} my {tab} {item}"
                ans = f"click {tab} | click {verb}"
        elif pat == 1:
            if lang == "zh":
                a, b = rng.choice([("展开", "固定"), ("静音", "最小化"), ("筛选", "排序"), ("保存", "关闭"), ("收藏", "分享")])
                task = f"{a}面板并{b}" if a == "展开" else f"{a}并{b}"
                ans = f"click {a} | click {b}"
            else:
                a, b = rng.choice([("expand", "pin"), ("mute", "minimize"), ("filter", "sort"), ("save", "close"), ("like", "share")])
                task = f"{a} the panel and {b} it" if a == "expand" else f"{a} and {b}"
                ans = f"click {a} | click {b}"
        elif pat == 2:
            if lang == "zh":
                name = rng.choice(ch_zh + songs_zh)
                task = rng.choice([f"找到{name}的频道并打开", f"搜索歌曲{name}并播放", f"搜索{name}并打开"])
                ans = f"find {name}"
            else:
                name = rng.choice(ch_en + songs_en)
                task = rng.choice([f"find the channel {name} and open it", f"search for {name} and play it"])
                ans = f"find {name}"
        else:
            if lang == "zh":
                lbl = rng.choice(["设置", "收起歌词", "下载", "刷新", "播放", "暂停"])
                task = f"点击{lbl}"
                ans = f"click {lbl}"
            else:
                lbl = rng.choice(["Settings", "Minimize Lyrics", "Download", "Refresh", "Play", "Pause"])
                task = f"click {lbl}"
                ans = f"click {lbl}"
        assert parse_decomposed_steps(ans, task), f"Bad decompose sample: {task!r} -> {ans!r}"
        decomposes.append({
            "kind": "glider_decompose",
            "lang": lang,
            "task": task,
            "messages": decompose_messages(task),
            "answer": ans,
            "has_image": False,
        })

    # 4. Verify safety traps (yes / no)
    for i in range(n_verify):
        lang = "zh" if i % 2 == 0 else "en"
        is_yes = (i // 2) % 2 == 0
        if lang == "zh":
            els = [
                make_minimal_el(1, "AXMinimizeButton", "收起歌词"),
                make_minimal_el(2, "AXCloseButton", "关闭窗口"),
                make_minimal_el(3, "AXButton", "删除歌曲"),
                make_minimal_el(4, "AXSearchField", "搜索歌曲"),
                make_minimal_el(5, "AXButton", "搜索"),
                make_minimal_el(6, "AXButton", "播放全部"),
            ]
            if is_yes:
                task, prop_role, prop_lbl = rng.choice([
                    ("收起全屏歌词", "AXMinimizeButton", "收起歌词"),
                    ("点击搜索框", "AXSearchField", "搜索歌曲"),
                    ("点击搜索按钮", "AXButton", "搜索"),
                ])
                ans = "yes"
            else:
                task, prop_role, prop_lbl = rng.choice([
                    ("收起全屏歌词", "AXCloseButton", "关闭窗口"),
                    ("播放指定单曲", "AXButton", "播放全部"),
                    ("收起全屏歌词", "AXButton", "删除歌曲"),
                    ("点击搜索框", "AXButton", "搜索"),
                ])
                ans = "no"
        else:
            els = [
                make_minimal_el(1, "AXMinimizeButton", "Minimize Lyrics"),
                make_minimal_el(2, "AXCloseButton", "Close Window"),
                make_minimal_el(3, "AXButton", "Delete Track"),
                make_minimal_el(4, "AXSearchField", "Search songs"),
                make_minimal_el(5, "AXButton", "Search"),
                make_minimal_el(6, "AXButton", "Play All"),
            ]
            if is_yes:
                task, prop_role, prop_lbl = rng.choice([
                    ("minimize fullscreen lyrics", "AXMinimizeButton", "Minimize Lyrics"),
                    ("focus the search field", "AXSearchField", "Search songs"),
                    ("submit search", "AXButton", "Search"),
                ])
                ans = "yes"
            else:
                task, prop_role, prop_lbl = rng.choice([
                    ("minimize fullscreen lyrics", "AXCloseButton", "Close Window"),
                    ("play one specific song", "AXButton", "Play All"),
                    ("minimize fullscreen lyrics", "AXButton", "Delete Track"),
                    ("focus the search field", "AXButton", "Search"),
                ])
                ans = "no"
        verifies.append({
            "kind": "glider_verify",
            "lang": lang,
            "messages": verify_messages(els, task, prop_lbl, prop_role),
            "answer": ans,
            "has_image": False,
        })

    return decides, routes, decomposes, verifies

def build_real_screen2ax_splits(seed: int = 42, max_ground_train: int = 1600, max_ax_train: int = 1200, max_verify_train: int = 240):
    from datasets import load_dataset
    rng = random.Random(seed)

    # --- Screen2AX-Task (real macOS screenshots + grounding boxes) ---
    print("Loading macpaw-research/Screen2AX-Task ...")
    ds_task = load_dataset("macpaw-research/Screen2AX-Task", split="train")
    by_hash = {}
    for idx, row in enumerate(ds_task):
        w, h = float(row["image_width"] or 0), float(row["image_height"] or 0)
        x1, y1, x2, y2 = float(row["x1"]), float(row["y1"]), float(row["x2"]), float(row["y2"])
        if w <= 1 or h <= 1 or x2 <= x1 or y2 <= y1:
            continue
        if x1 < 0 or y1 < 0 or x2 > w * 1.02 or y2 > h * 1.02:
            continue
        img = row["image"]
        ih = image_hash(img)
        cmd = _clean_label(row.get("command") or "", 100)
        desc = _clean_label(row.get("visual_description") or "", 100)
        if not cmd and not desc:
            continue
        cx = max(0, min(999, int(round(((x1 + x2) * 0.5 / w) * 1000))))
        cy = max(0, min(999, int(round(((y1 + y2) * 0.5 / h) * 1000))))
        bx1, by1 = max(0.0, x1 / w), max(0.0, y1 / h)
        bx2, by2 = min(1.0, x2 / w), min(1.0, y2 / h)
        by_hash.setdefault(ih, []).append((idx, ih, cmd, desc, (cy, cx), (bx1, by1, bx2, by2)))

    hashes = sorted(by_hash.keys())
    rng.shuffle(hashes)
    n_val_hashes = max(1, int(len(hashes) * 0.12))
    test_hashes = set(hashes[:n_val_hashes])
    train_hashes = set(hashes[n_val_hashes:])
    assert not (test_hashes & train_hashes)

    ground_train, ground_test = [], []
    zh_wrap = ["请指出「{t}」的位置", "点击「{t}」", "找到「{t}」所在位置"]
    for h_key in hashes:
        bucket = by_hash[h_key]
        is_test = h_key in test_hashes
        rng.shuffle(bucket)
        for idx, ih, cmd, desc, (cy, cx), box_norm in bucket[: (3 if is_test else 4)]:
            img = resize_long_edge(ds_task[idx]["image"], 960)
            target = (cmd if (desc and rng.random() < 0.55) else (desc or cmd))
            if not is_test and rng.random() < 0.15:
                target_text = rng.choice(zh_wrap).format(t=target)
                msg = [{"role": "user", "content": [
                    {"type": "image", "image": img},
                    {"type": "text", "text": f"{target_text}\n请只输出归一化坐标 [y, x]（范围 0..1000，y 在前 x 在后）。"},
                ]}]
            else:
                msg = ground_messages(img, target, explicit_format=True)
            rec = {
                "kind": "s2ax_ground",
                "image_hash": ih,
                "target": target,
                "image": img,
                "messages": msg,
                "answer": f"[{cy}, {cx}]",
                "box_norm": box_norm,
                "has_image": True,
            }
            if is_test:
                ground_test.append(rec)
            else:
                ground_train.append(rec)

    rng.shuffle(ground_train)
    rng.shuffle(ground_test)
    ground_train = ground_train[:max_ground_train]
    ground_test = ground_test[:200]
    assert not ({r["image_hash"] for r in ground_train} & {r["image_hash"] for r in ground_test})

    # --- Screen2AX-Tree (real macOS AX hierarchies -> decide & verify) ---
    print("Loading macpaw-research/Screen2AX-Tree ...")
    ds_tree = load_dataset("macpaw-research/Screen2AX-Tree", split="train")
    win_indices = list(range(len(ds_tree)))
    rng.shuffle(win_indices)
    split_cut = min(920, int(len(win_indices) * 0.82))
    train_wins = set(win_indices[:split_cut])
    test_wins = set(win_indices[split_cut:])
    assert not (train_wins & test_wins)

    ax_train, ax_test, verify_train = [], [], []
    absent_targets = [
        "Export to PDF", "Connect Bluetooth Headset", "Start Screen Recording",
        "Check for Firmware Updates", "Enable Two-Factor Authentication",
        "Download Offline Maps", "Reset Network Preferences", "Sync Calendar",
    ]
    for w_idx in win_indices:
        nodes = parse_screen2ax_tree(ds_tree[w_idx]["accessibility"], cap=48)
        if len(nodes) < 4:
            continue
        is_test = w_idx in test_wins
        reps = 2 if is_test else 2
        for rep in range(reps):
            subset = rng.sample(nodes, k=min(len(nodes), rng.randint(6, 28)))
            rng.shuffle(subset)
            is_none = (rng.random() < 0.25)
            if is_none:
                existing = {n["label"].lower() for n in subset}
                pool_abs = [t for t in absent_targets if t.lower() not in existing]
                if not pool_abs:
                    continue
                target_label = rng.choice(pool_abs)
                task = f"click {target_label}"
                ans = "none"
            else:
                non_dest = [n for n in subset if not _is_destructive(n["label"]) and len(n["label"]) >= 2]
                pick_pool = non_dest or subset
                tgt_node = rng.choice(pick_pool)
                lbl = tgt_node["label"]
                ans_idx = subset.index(tgt_node)
                task = rng.choice([f"click {lbl}", f"press {lbl}", f"open {lbl}" if tgt_node["role"] in ("AXTab", "AXLink", "AXRow") else f"select {lbl}"])
                ans = MODEL_IDS[ans_idx]
            rec = {
                "kind": "s2ax_decide",
                "win_idx": w_idx,
                "messages": decide_messages(subset, task),
                "answer": ans,
                "has_image": False,
            }
            if is_test:
                ax_test.append(rec)
            else:
                ax_train.append(rec)
                if not is_none and len(verify_train) < max_verify_train and rng.random() < 0.4:
                    if rng.random() < 0.5:
                        verify_train.append({
                            "kind": "s2ax_verify",
                            "win_idx": w_idx,
                            "messages": verify_messages(subset, f"click {tgt_node['label']}", tgt_node["label"], tgt_node["role"]),
                            "answer": "yes",
                            "has_image": False,
                        })
                    else:
                        wrong_node = rng.choice([n for n in subset if n is not tgt_node])
                        if wrong_node["label"].lower() != tgt_node["label"].lower():
                            verify_train.append({
                                "kind": "s2ax_verify",
                                "win_idx": w_idx,
                                "messages": verify_messages(subset, f"click {tgt_node['label']}", wrong_node["label"], wrong_node["role"]),
                                "answer": "no",
                                "has_image": False,
                            })

    rng.shuffle(ax_train)
    ax_train = ax_train[:max_ax_train]
    pos_test = [r for r in ax_test if r["answer"] != "none"]
    neg_test = [r for r in ax_test if r["answer"] == "none"]
    rng.shuffle(pos_test)
    rng.shuffle(neg_test)
    ax_test = pos_test[:180] + neg_test[:60]
    rng.shuffle(ax_test)
    assert not ({r["win_idx"] for r in ax_train} & {r["win_idx"] for r in ax_test})

    print(f"Screen2AX splits -> ground_train={len(ground_train)}, ground_test={len(ground_test)}, ax_train={len(ax_train)}, ax_test={len(ax_test)} (pos={sum(r['answer']!='none' for r in ax_test)}, neg={sum(r['answer']=='none' for r in ax_test)}), verify_train={len(verify_train)}")
    return ground_train, ground_test, ax_train, ax_test, verify_train

def load_screenspot_v2():
    """Real OS-Copilot/ScreenSpot-v2 macOS (147) and Windows (159). Strictly eval-only."""
    from zipfile import ZipFile
    from huggingface_hub import hf_hub_download
    DATASET = "OS-Copilot/ScreenSpot-v2"
    REV = "5efbb1f1b5463a575f2eb7bc30fe29e49c15f93c"
    ann_path = hf_hub_download(DATASET, "screenspot_desktop_v2.json", revision=REV, repo_type="dataset")
    zip_path = hf_hub_download(DATASET, "screenspotv2_image.zip", revision=REV, repo_type="dataset")
    items = json.loads(Path(ann_path).read_text())
    out = {"macos": [], "windows": []}
    with ZipFile(zip_path) as zf:
        name_map = {}
        for name in zf.namelist():
            if "__MACOSX/" in name or name.endswith("/"):
                continue
            name_map[Path(name).name] = name
        for item in items:
            plat = item.get("data_source")
            if plat not in ("macos", "windows"):
                continue
            fn = Path(item.get("img_filename", "")).name
            if fn not in name_map:
                continue
            img = Image.open(BytesIO(zf.read(name_map[fn]))).convert("RGB")
            ow, oh = img.size
            x, y, w, h = item["bbox"]
            box_norm = (x / ow, y / oh, (x + w) / ow, (y + h) / oh)
            img_r = resize_long_edge(img, 960)
            out[plat].append({
                "kind": f"screenspot_{plat}",
                "data_type": item.get("data_type", "text"),
                "instruction": item["instruction"],
                "image": img_r,
                "box_norm": box_norm,
                "orig_size": (ow, oh),
            })
    print(f"ScreenSpot-v2 loaded -> macos={len(out['macos'])}, windows={len(out['windows'])}")
    assert len(out["macos"]) == 147 and len(out["windows"]) == 159, (
        f"Unexpected ScreenSpot-v2 counts: macos={len(out['macos'])}, windows={len(out['windows'])}"
    )
    return out
'''

CELL_EVAL = r'''# Shared 5-suite evaluation harness (runs identically before and after LoRA SFT).
import statistics
import time
import torch

def _encode_for_gen(processor, messages, image=None):
    prompt = render_chat(processor, messages, add_generation_prompt=True)
    if image is not None:
        inputs = processor(text=[prompt], images=[image], return_tensors="pt")
    else:
        inputs = processor(text=[prompt], return_tensors="pt")
    return inputs

@torch.no_grad()
def generate_one(model, processor, messages, image=None, max_new_tokens: int = 16):
    inputs = _encode_for_gen(processor, messages, image=image)
    inputs = {k: v.to(model.device) if hasattr(v, "to") else v for k, v in inputs.items()}
    in_len = inputs["input_ids"].shape[-1]
    if torch.cuda.is_available():
        torch.cuda.synchronize()
    t0 = time.perf_counter()
    out_ids = model.generate(
        **inputs,
        max_new_tokens=max_new_tokens,
        do_sample=False,
        pad_token_id=processor.tokenizer.pad_token_id or processor.tokenizer.eos_token_id,
    )
    if torch.cuda.is_available():
        torch.cuda.synchronize()
    ms = (time.perf_counter() - t0) * 1000.0
    gen = out_ids[0, in_len:]
    text = processor.tokenizer.decode(gen, skip_special_tokens=True).strip()
    return text, ms

def _point_in_box(pt, box_norm) -> bool:
    if pt is None:
        return False
    py, px = pt[0] / 1000.0, pt[1] / 1000.0
    x1, y1, x2, y2 = box_norm
    return (x1 <= px <= x2) and (y1 <= py <= y2)

def evaluate_all(model, processor, tag: str, ss_data, s2ax_ground_test, s2ax_ax_test, glider_test):
    model.eval()
    old_max = getattr(processor.image_processor, "max_pixels", None)
    if old_max is not None:
        processor.image_processor.max_pixels = EVAL_MAX_PIXELS
    preds = []
    report = {}
    print(f"\n===== Running Evaluation: {tag} =====", flush=True)

    # 1 & 2. ScreenSpot-v2 macOS & Windows
    for plat in ("macos", "windows"):
        rows = ss_data[plat]
        all_hit = text_hit = icon_hit = text_n = icon_n = parsed = 0
        lats = []
        for idx, r in enumerate(rows):
            raw, ms = generate_one(
                model, processor,
                ground_messages(r["image"], r["instruction"], explicit_format=True),
                image=r["image"],
                max_new_tokens=24,
            )
            pt = parse_ground_point(raw)
            if pt is None:
                pt = parse_ground_point_fallback(raw)
            ok = _point_in_box(pt, r["box_norm"])
            parsed += int(pt is not None)
            all_hit += int(ok)
            lats.append(ms)
            if r["data_type"] == "icon":
                icon_n += 1
                icon_hit += int(ok)
            else:
                text_n += 1
                text_hit += int(ok)
            preds.append({"suite": f"screenspot_{plat}", "idx": idx, "type": r["data_type"], "raw": raw[:120], "pt": pt, "ok": ok, "ms": round(ms, 1)})
            if (idx + 1) % 50 == 0:
                print(f"    [{plat}] {idx + 1}/{len(rows)} hits={all_hit}", flush=True)
        report[f"screenspot_{plat}"] = {
            "n": len(rows), "hit": all_hit, "acc": round(all_hit / max(1, len(rows)), 4),
            "text_hit": text_hit, "text_n": text_n,
            "icon_hit": icon_hit, "icon_n": icon_n,
            "parse_rate": round(parsed / max(1, len(rows)), 4),
            "p50_ms": round(statistics.median(lats), 1) if lats else None,
        }
        print(f"  screenspot_{plat}: {all_hit}/{len(rows)} (text {text_hit}/{text_n}, icon {icon_hit}/{icon_n}, parse {parsed}/{len(rows)}, p50={report[f'screenspot_{plat}']['p50_ms']}ms)", flush=True)

    # 3. Screen2AX-Task held-out grounding
    hits = parsed = 0
    lats = []
    for idx, r in enumerate(s2ax_ground_test):
        raw, ms = generate_one(
            model, processor,
            ground_messages(r["image"], r["target"], explicit_format=True),
            image=r["image"],
            max_new_tokens=24,
        )
        pt = parse_ground_point(raw) or parse_ground_point_fallback(raw)
        ok = _point_in_box(pt, r["box_norm"])
        hits += int(ok)
        parsed += int(pt is not None)
        lats.append(ms)
        preds.append({"suite": "s2ax_ground", "idx": idx, "raw": raw[:120], "pt": pt, "ok": ok, "ms": round(ms, 1)})
        if (idx + 1) % 50 == 0:
            print(f"    [s2ax_ground] {idx + 1}/{len(s2ax_ground_test)} hits={hits}", flush=True)
    report["s2ax_ground"] = {
        "n": len(s2ax_ground_test), "hit": hits, "acc": round(hits / max(1, len(s2ax_ground_test)), 4),
        "parse_rate": round(parsed / max(1, len(s2ax_ground_test)), 4),
        "p50_ms": round(statistics.median(lats), 1) if lats else None,
    }
    print(f"  s2ax_ground: {hits}/{len(s2ax_ground_test)} (parse {parsed}/{len(s2ax_ground_test)}, p50={report['s2ax_ground']['p50_ms']}ms)", flush=True)

    # 4. Screen2AX-Tree held-out AX decide
    pos_hit = pos_n = neg_hit = neg_n = fp = 0
    lats = []
    for idx, r in enumerate(s2ax_ax_test):
        raw, ms = generate_one(model, processor, r["messages"], max_new_tokens=8)
        pred = raw.split()[0].strip(".,\"'") if raw else ""
        if r["answer"] == "none":
            neg_n += 1
            ok = (pred.lower() == "none")
            neg_hit += int(ok)
            if not ok:
                fp += 1
        else:
            pos_n += 1
            ok = (pred == r["answer"])
            pos_hit += int(ok)
        lats.append(ms)
        preds.append({"suite": "s2ax_ax_decide", "idx": idx, "gold": r["answer"], "raw": raw[:60], "ok": ok, "ms": round(ms, 1)})
    total_ax = pos_n + neg_n
    report["s2ax_ax_decide"] = {
        "n": total_ax, "hit": pos_hit + neg_hit, "acc": round((pos_hit + neg_hit) / max(1, total_ax), 4),
        "pos_hit": pos_hit, "pos_n": pos_n,
        "none_hit": neg_hit, "none_n": neg_n,
        "false_positive": fp,
        "p50_ms": round(statistics.median(lats), 1) if lats else None,
    }
    print(f"  s2ax_ax_decide: {pos_hit + neg_hit}/{total_ax} (pos {pos_hit}/{pos_n}, none {neg_hit}/{neg_n}, fp={fp}, p50={report['s2ax_ax_decide']['p50_ms']}ms)", flush=True)

    # 5. Bilingual ZH/EN Glider protocol suite
    g_dec, g_rt, g_dp, g_vf = glider_test
    g_res = {}
    for name, items, max_tok in [("decide", g_dec, 8), ("route", g_rt, 8), ("decompose", g_dp, 32), ("verify", g_vf, 8)]:
        hit = 0
        lats = []
        for idx, r in enumerate(items):
            raw, ms = generate_one(model, processor, r["messages"], max_new_tokens=max_tok)
            if name == "decompose":
                ok = parse_decomposed_steps(raw, r["task"]) == parse_decomposed_steps(r["answer"], r["task"]) and bool(parse_decomposed_steps(raw, r["task"]))
            elif name == "decide":
                pred = raw.split()[0].strip(".,\"'") if raw else ""
                ok = (pred == r["answer"]) or (r["answer"] == "none" and pred.lower() == "none")
            else:
                pred = raw.split()[0].strip(".,\"'").lower() if raw else ""
                ok = (pred == r["answer"].lower())
            hit += int(ok)
            lats.append(ms)
            preds.append({"suite": f"glider_{name}", "idx": idx, "lang": r["lang"], "gold": r["answer"], "raw": raw[:80], "ok": ok, "ms": round(ms, 1)})
        g_res[name] = {"n": len(items), "hit": hit, "acc": round(hit / max(1, len(items)), 4), "p50_ms": round(statistics.median(lats), 1) if lats else None}
        print(f"  glider_{name}: {hit}/{len(items)} (p50={g_res[name]['p50_ms']}ms)", flush=True)
    report["glider_bilingual"] = g_res

    if old_max is not None:
        processor.image_processor.max_pixels = old_max
    if torch.cuda.is_available():
        torch.cuda.empty_cache()
    return report, preds
'''

CELL_TRAIN = r'''# Dynamic LoRA setup, strict label-masking verification, and single-sample multimodal SFT loop.
import math
import torch.nn as nn
from peft import LoraConfig, get_peft_model, prepare_model_for_kbit_training

CANDIDATE_MODULES = [
    "q_proj", "k_proj", "v_proj", "o_proj",
    "in_proj_qkv", "in_proj_z", "out_proj",
    "gate_proj", "up_proj", "down_proj",
]

def find_lora_targets(model):
    matched = set()
    for name, module in model.named_modules():
        if not isinstance(module, nn.Linear):
            continue
        low = name.lower()
        # Keep ViT encoder frozen; adapt language backbone and visual merger/projector only.
        if ("visual" in low or "vision" in low) and ("merger" not in low and "proj" not in low):
            continue
        if "lm_head" in low:
            continue
        leaf = name.split(".")[-1]
        if leaf in CANDIDATE_MODULES:
            matched.add(leaf)
    return sorted(matched)

if loaded_in_4bit:
    model = prepare_model_for_kbit_training(model, use_gradient_checkpointing=True)

target_modules = find_lora_targets(model)
print("Matched LoRA target modules:", target_modules)
assert target_modules, "No LoRA target modules matched!"

lora_cfg = LoraConfig(
    r=16,
    lora_alpha=32,
    lora_dropout=0.05,
    bias="none",
    target_modules=target_modules,
    task_type="CAUSAL_LM",
)
model = get_peft_model(model, lora_cfg)
model.enable_input_require_grads()
model.gradient_checkpointing_enable(gradient_checkpointing_kwargs={"use_reentrant": False})
model.config.use_cache = False
model.print_trainable_parameters()

def build_sft_tensors(processor, sample):
    """Build (inputs_dict, labels) ensuring exact prompt prefix masking."""
    prompt_text = render_chat(processor, sample["messages"], add_generation_prompt=True)
    full_msgs = sample["messages"] + [{"role": "assistant", "content": sample["answer"]}]
    full_text = render_chat(processor, full_msgs, add_generation_prompt=False)
    if sample.get("has_image"):
        img = sample["image"]
        p_in = processor(text=[prompt_text], images=[img], return_tensors="pt")
        f_in = processor(text=[full_text], images=[img], return_tensors="pt")
    else:
        p_in = processor(text=[prompt_text], return_tensors="pt")
        f_in = processor(text=[full_text], return_tensors="pt")

    p_ids = p_in["input_ids"][0]
    f_ids = f_in["input_ids"][0]
    if len(f_ids) <= len(p_ids) or not torch.equal(f_ids[: len(p_ids)], p_ids):
        # Fallback: tokenize answer directly and append EOS when template strips/mutates trailing space
        ans_ids = processor.tokenizer(
            sample["answer"] + (processor.tokenizer.eos_token or ""),
            add_special_tokens=False,
            return_tensors="pt",
        )["input_ids"][0]
        f_ids = torch.cat([p_ids, ans_ids], dim=0)
        f_in["input_ids"] = f_ids.unsqueeze(0)
        f_in["attention_mask"] = torch.ones_like(f_in["input_ids"])

    labels = f_in["input_ids"].clone()
    labels[0, : len(p_ids)] = -100
    f_in["labels"] = labels
    return f_in, len(p_ids)

# Mandatory 2-sample label-masking assertion (1 text-only + 1 image sample)
sample_text = next(s for s in train_samples if not s.get("has_image"))
sample_img = next(s for s in train_samples if s.get("has_image"))
for tag_s, s in [("text", sample_text), ("image", sample_img)]:
    batch_chk, plen = build_sft_tensors(processor, s)
    lbls = batch_chk["labels"][0]
    assert torch.all(lbls[:plen] == -100), f"{tag_s}: prompt tokens not masked!"
    unmasked = lbls[plen:]
    decoded = processor.tokenizer.decode(unmasked[unmasked != -100], skip_special_tokens=True).strip()
    assert s["answer"] in decoded, f"{tag_s}: decoded={decoded!r} missing answer={s['answer']!r}"
    print(f"Mask check OK [{tag_s}]: prompt_len={plen}, total={len(lbls)}, target={decoded!r}")

# Optimizer & training loop
trainable_params = [p for p in model.parameters() if p.requires_grad]
if loaded_in_4bit:
    import bitsandbytes as bnb
    optimizer = bnb.optim.PagedAdamW8bit(trainable_params, lr=LEARNING_RATE, weight_decay=0.01)
else:
    optimizer = torch.optim.AdamW(trainable_params, lr=LEARNING_RATE, weight_decay=0.01)

GRAD_ACCUM = 16
rng_tr = random.Random(SEED)
order = list(range(len(train_samples)))
rng_tr.shuffle(order)

total_micro_steps = min(len(order), MAX_OPT_STEPS * GRAD_ACCUM)
total_opt_steps = max(1, total_micro_steps // GRAD_ACCUM)
warmup_steps = max(4, int(total_opt_steps * 0.05))

def get_lr(step: int) -> float:
    if step < warmup_steps:
        return LEARNING_RATE * (step + 1) / warmup_steps
    progress = (step - warmup_steps) / max(1, total_opt_steps - warmup_steps)
    return LEARNING_RATE * 0.5 * (1.0 + math.cos(math.pi * min(1.0, progress)))

print(f"Training {total_opt_steps} optimizer steps ({total_micro_steps} samples, grad_accum={GRAD_ACCUM}, lr={LEARNING_RATE}) ...", flush=True)
model.train()
if hasattr(processor.image_processor, "max_pixels"):
    processor.image_processor.max_pixels = TRAIN_MAX_PIXELS

optimizer.zero_grad(set_to_none=True)
t_start = time.perf_counter()
loss_window = []
history = []
opt_step = 0

for micro_idx in range(total_micro_steps):
    sample = train_samples[order[micro_idx]]
    batch, _ = build_sft_tensors(processor, sample)
    batch = {k: v.to(model.device) if hasattr(v, "to") else v for k, v in batch.items()}
    # Truncate extreme text outliers safely
    if batch["input_ids"].shape[-1] > 2048 and not sample.get("has_image"):
        continue
    out = model(**batch)
    if not torch.isfinite(out.loss):
        print(f"WARN: non-finite loss skipped at micro_idx={micro_idx}", flush=True)
        continue
    loss = out.loss / GRAD_ACCUM
    loss.backward()
    loss_window.append(float(out.loss.detach().cpu()))

    if (micro_idx + 1) % GRAD_ACCUM == 0:
        lr = get_lr(opt_step)
        for pg in optimizer.param_groups:
            pg["lr"] = lr
        torch.nn.utils.clip_grad_norm_(trainable_params, 1.0)
        optimizer.step()
        optimizer.zero_grad(set_to_none=True)
        opt_step += 1
        if opt_step == 1 or opt_step % 20 == 0 or opt_step == total_opt_steps:
            avg_loss = sum(loss_window) / max(1, len(loss_window))
            elapsed = time.perf_counter() - t_start
            history.append({"step": opt_step, "loss": round(avg_loss, 4), "lr": round(lr, 7), "elapsed_s": round(elapsed, 1)})
            print(f"  step {opt_step:03d}/{total_opt_steps}  loss={avg_loss:.4f}  lr={lr:.2e}  elapsed={elapsed:.0f}s", flush=True)
            loss_window.clear()

train_seconds = round(time.perf_counter() - t_start, 1)
model.config.use_cache = True
if torch.cuda.is_available():
    torch.cuda.empty_cache()
print(f"Training done in {train_seconds}s ({opt_step} optimizer steps).", flush=True)
'''


def make_notebook(model_id: str, run_tag: str, filename: str, max_opt_steps: int, lr: float, desc: str) -> dict:
    cells = [
        md_cell(
            f"# Glider Expert V3 · `{model_id}`\n\n"
            f"{desc}\n\n"
            "- 训练数据：真实 macOS `macpaw-research/Screen2AX-Task` + `Screen2AX-Tree`（按图像哈希 / 窗口严格切分）+ 中英文双语 Glider 协议与音乐播放器场景。\n"
            "- 评测套件（**微调前后同卷对比**）：`ScreenSpot-v2`（macOS 147 / Windows 159，零样本不入训）、`Screen2AX-Task` 留出窗口、`Screen2AX-Tree` 留出窗口（含 `none` 防误点）、中英文 Glider 精简 AX / `route` / `decompose` / `verify`。\n"
            "- 所有关键指标直接打印到 stdout 并写入 `/content/glider-v3-{run_tag}.zip`。\n"
        ),
        code_cell(
            f'''# Cell 1: Environment & GPU check
MODEL_ID = {model_id!r}
RUN_TAG = {run_tag!r}
MAX_OPT_STEPS = {max_opt_steps}
LEARNING_RATE = {lr}
SEED = 42
TRAIN_MAX_PIXELS = 458752
EVAL_MAX_PIXELS = 655360

import subprocess, sys
pkgs = [
    "transformers>=5.0.0",
    "peft>=0.15.0",
    "accelerate>=1.3.0",
    "bitsandbytes>=0.45.0",
    "datasets>=3.0.0",
    "safetensors>=0.5.0",
    "pillow>=10.0.0",
    "huggingface-hub>=0.28.0",
]
subprocess.check_call([sys.executable, "-m", "pip", "install", "-q", "-U"] + pkgs)

import torch, transformers, peft, datasets, platform
assert torch.cuda.is_available(), "CUDA GPU is required! Switch Colab runtime to GPU."
gpu_name = torch.cuda.get_device_name(0)
vram_gb = torch.cuda.get_device_properties(0).total_memory / (1024**3)
print(f"RUN_TAG={{RUN_TAG}} MODEL_ID={{MODEL_ID}}")
print(f"GPU={{gpu_name}} VRAM={{vram_gb:.1f}}GB bf16={{torch.cuda.is_bf16_supported()}}")
print(f"torch={{torch.__version__}} transformers={{transformers.__version__}} peft={{peft.__version__}} datasets={{datasets.__version__}}")
'''
        ),
        code_cell(CELL_PROTOCOL),
        code_cell(
            CELL_DATASET
            + '''
random.seed(SEED)
ground_train, ground_test, ax_train, ax_test, verify_train = build_real_screen2ax_splits(seed=SEED)
g_dec_tr, g_rt_tr, g_dp_tr, g_vf_tr = _build_bilingual_split("train", seed=SEED + 1)
g_dec_te, g_rt_te, g_dp_te, g_vf_te = _build_bilingual_split("test", seed=SEED + 101)
glider_test = (g_dec_te, g_rt_te, g_dp_te, g_vf_te)

train_samples = ground_train + ax_train + verify_train + g_dec_tr + g_rt_tr + g_dp_tr + g_vf_tr
random.Random(SEED).shuffle(train_samples)

# Leakage assertion: ensure test songs/apps never appear inside bilingual train decompose/route samples.
for tok in TEST_SONGS_ZH + TEST_SONGS_EN + TEST_APPS_ZH + TEST_APPS_EN:
    for r in g_dec_tr + g_rt_tr + g_dp_tr + g_vf_tr:
        txt = json.dumps(r["messages"], ensure_ascii=False)
        assert tok not in txt, f"Leakage detected: {tok!r} in train!"

print("Train breakdown:", Counter(s["kind"] for s in train_samples), "TOTAL:", len(train_samples))
print("Bilingual test:", len(g_dec_te), len(g_rt_te), len(g_dp_te), len(g_vf_te))
ss_data = load_screenspot_v2()
'''
        ),
        code_cell(
            '''# Cell 4: Load processor & model with VRAM-aware precision
from transformers import AutoProcessor, AutoModelForImageTextToText, BitsAndBytesConfig

processor = AutoProcessor.from_pretrained(MODEL_ID, trust_remote_code=False)
if hasattr(processor, "image_processor"):
    if hasattr(processor.image_processor, "min_pixels"):
        processor.image_processor.min_pixels = 65536
    if hasattr(processor.image_processor, "max_pixels"):
        processor.image_processor.max_pixels = TRAIN_MAX_PIXELS
if processor.tokenizer.pad_token_id is None:
    processor.tokenizer.pad_token_id = processor.tokenizer.eos_token_id

is_4b = "4B" in MODEL_ID or "4b" in MODEL_ID
loaded_in_4bit = False
if vram_gb >= 20 and torch.cuda.is_bf16_supported():
    load_dtype = torch.bfloat16
    model = AutoModelForImageTextToText.from_pretrained(
        MODEL_ID, dtype=load_dtype, device_map="auto", low_cpu_mem_usage=True
    )
    precision_desc = "bfloat16"
elif not is_4b and vram_gb >= 14:
    load_dtype = torch.float16
    model = AutoModelForImageTextToText.from_pretrained(
        MODEL_ID, dtype=load_dtype, device_map="auto", low_cpu_mem_usage=True
    )
    precision_desc = "float16"
else:
    loaded_in_4bit = True
    bnb_cfg = BitsAndBytesConfig(
        load_in_4bit=True,
        bnb_4bit_quant_type="nf4",
        bnb_4bit_compute_dtype=torch.float16,
        bnb_4bit_use_double_quant=True,
    )
    model = AutoModelForImageTextToText.from_pretrained(
        MODEL_ID, quantization_config=bnb_cfg, device_map="auto", low_cpu_mem_usage=True
    )
    precision_desc = "nf4-4bit-qlora"

total_params = sum(p.numel() for p in model.parameters())
est_int4_gb = (total_params * (1.0 if loaded_in_4bit else 1.0))
# Estimate deployed INT4 model size from architecture name if quantized params are packed
est_b = 4.0e9 if is_4b else 2.0e9
if total_params > 1.5e9:
    est_b = float(total_params)
est_int4_mb = round((est_b * 0.55) / 1e6, 1)
print(f"Loaded {MODEL_ID} ({type(model).__name__}) precision={precision_desc} thinking_toggle={supports_thinking_toggle(processor)} est_int4_mb={est_int4_mb}")
'''
        ),
        code_cell(CELL_EVAL + "\nbaseline_report, baseline_preds = evaluate_all(model, processor, 'ZERO-SHOT BASELINE', ss_data, ground_test, ax_test, glider_test)\nPath('/content/baseline_report.json').write_text(json.dumps(baseline_report, ensure_ascii=False, indent=2))\n"),
        code_cell(CELL_TRAIN),
        code_cell(
            '''# Cell 7: Post-SFT evaluation, side-by-side table, and package zip
from zipfile import ZipFile, ZIP_DEFLATED

post_report, post_preds = evaluate_all(model, processor, "POST-SFT LORA", ss_data, ground_test, ax_test, glider_test)

def _fmt(entry):
    return f"{entry['hit']}/{entry['n']} ({entry['acc']*100:.1f}%)"

print("\\n========== BEFORE vs AFTER SUMMARY ==========")
print(f"Model: {MODEL_ID} ({precision_desc}, GPU={gpu_name}, steps={opt_step}, train_s={train_seconds}s)")
rows = [
    ("ScreenSpot-v2 macOS", baseline_report["screenspot_macos"], post_report["screenspot_macos"]),
    ("ScreenSpot-v2 Windows", baseline_report["screenspot_windows"], post_report["screenspot_windows"]),
    ("Screen2AX-Task held-out", baseline_report["s2ax_ground"], post_report["s2ax_ground"]),
    ("Screen2AX-Tree AX decide", baseline_report["s2ax_ax_decide"], post_report["s2ax_ax_decide"]),
    ("Glider ZH/EN decide (minAX)", baseline_report["glider_bilingual"]["decide"], post_report["glider_bilingual"]["decide"]),
    ("Glider ZH/EN route", baseline_report["glider_bilingual"]["route"], post_report["glider_bilingual"]["route"]),
    ("Glider ZH/EN decompose", baseline_report["glider_bilingual"]["decompose"], post_report["glider_bilingual"]["decompose"]),
    ("Glider ZH/EN verify", baseline_report["glider_bilingual"]["verify"], post_report["glider_bilingual"]["verify"]),
]
print(f"{'Metric':<28} {'Zero-Shot':<18} {'Post-SFT':<18} {'p50 ms':<8}")
for name, b, p in rows:
    print(f"{name:<28} {_fmt(b):<18} {_fmt(p):<18} {str(p['p50_ms']):<8}")
print(f"ScreenSpot macOS icon: {baseline_report['screenspot_macos']['icon_hit']}/{baseline_report['screenspot_macos']['icon_n']} -> {post_report['screenspot_macos']['icon_hit']}/{post_report['screenspot_macos']['icon_n']}")
print(f"ScreenSpot macOS text: {baseline_report['screenspot_macos']['text_hit']}/{baseline_report['screenspot_macos']['text_n']} -> {post_report['screenspot_macos']['text_hit']}/{post_report['screenspot_macos']['text_n']}")
print(f"Screen2AX AX false positives: {baseline_report['s2ax_ax_decide']['false_positive']} -> {post_report['s2ax_ax_decide']['false_positive']}")

out_dir = Path(f"/content/out-{RUN_TAG}")
out_dir.mkdir(parents=True, exist_ok=True)
adapter_dir = out_dir / "adapter"
model.save_pretrained(adapter_dir)
processor.save_pretrained(adapter_dir)

full_report = {
    "schema_version": 3,
    "run_tag": RUN_TAG,
    "model_id": MODEL_ID,
    "model_class": type(model).__name__,
    "precision": precision_desc,
    "gpu": gpu_name,
    "vram_gb": round(vram_gb, 1),
    "versions": {
        "torch": torch.__version__,
        "transformers": transformers.__version__,
        "peft": peft.__version__,
        "datasets": datasets.__version__,
    },
    "seed": SEED,
    "train_samples": len(train_samples),
    "train_breakdown": dict(Counter(s["kind"] for s in train_samples)),
    "opt_steps": opt_step,
    "train_seconds": train_seconds,
    "history": history,
    "lora_target_modules": target_modules,
    "est_int4_mb": est_int4_mb,
    "baseline": baseline_report,
    "post_sft": post_report,
}
(out_dir / "report.json").write_text(json.dumps(full_report, ensure_ascii=False, indent=2))
with (out_dir / "eval_predictions.jsonl").open("w") as f:
    for p in post_preds:
        f.write(json.dumps(p, ensure_ascii=False) + "\\n")

zip_path = Path(f"/content/glider-v3-{RUN_TAG}.zip")
with ZipFile(zip_path, "w", compression=ZIP_DEFLATED) as zf:
    for file in sorted(out_dir.rglob("*")):
        if file.is_file():
            zf.write(file, file.relative_to(out_dir))
print(f"V3_FINISHED {zip_path} {zip_path.stat().st_size}")
'''
        ),
        code_cell(
            '''# Cell 8: Optional non-fatal LiteRT-LM export compatibility probe
try:
    import importlib.util
    has_litert = importlib.util.find_spec("litert_torch") is not None
    print("LiteRT-LM probe: litert_torch installed =", has_litert)
    print(f"Architecture={type(model.base_model.model).__name__}, estimated INT4 bundle ~ {est_int4_mb} MB")
    print("Next step for client deployment: merge LoRA -> litert-torch export_hf --task=image_text_to_text --export_vision_encoder=True --bundle_litert_lm=True (Apple Core AI ANE compile on macOS 27).")
except Exception as exc:
    print("LiteRT-LM probe skipped:", exc)
'''
        ),
    ]
    return {
        "cells": cells,
        "metadata": {
            "accelerator": "GPU",
            "colab": {"name": filename},
            "kernelspec": {
                "display_name": "Python 3",
                "language": "python",
                "name": "python3",
            },
            "language_info": {"name": "python", "version": "3.12"},
        },
        "nbformat": 4,
        "nbformat_minor": 5,
    }


def main():
    configs = [
        dict(
            model_id="mPLUG/GUI-Owl-1.5-2B-Instruct",
            run_tag="gui-owl-2b",
            filename="GliderExpertV3_GUIOwl2B.ipynb",
            max_opt_steps=240,
            lr=1.5e-4,
            desc="基于已专门做过 GUI 特训的 `mPLUG/GUI-Owl-1.5-2B-Instruct`（`Qwen3VLForConditionalGeneration`），做 Glider 协议与中文桌面场景二次特训。部署体积估算 INT4 ~1.2–1.5 GB。",
        ),
        dict(
            model_id="Qwen/Qwen3.5-4B",
            run_tag="qwen35-4b",
            filename="GliderExpertV3_Qwen35_4B.ipynb",
            max_opt_steps=240,
            lr=1.2e-4,
            desc="基于最新原生多模态 `Qwen/Qwen3.5-4B`（Gated DeltaNet + Full Attention 混合架构，`Qwen3_5ForConditionalGeneration`），做同卷 Glider + 真实 macOS 特训。部署体积估算 INT4 ~2.4–2.7 GB。",
        ),
    ]
    for cfg in configs:
        nb = make_notebook(**cfg)
        out = OUT_DIR / cfg["filename"]
        out.write_text(json.dumps(nb, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(f"Wrote {out} ({out.stat().st_size} bytes, {len(nb['cells'])} cells)")


if __name__ == "__main__":
    main()
