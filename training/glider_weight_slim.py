#!/usr/bin/env python3
"""Glider V3.5 weight-slimming toolkit.

Supports BOTH Qwen3-VL (e.g., mPLUG/GUI-Owl-1.5-2B-Instruct) and Qwen3.5
(e.g., Qwen/Qwen3.5-4B) multimodal models:

Part A — Lossless Closure-Complete BPE Vocabulary Pruning:
  - Keeps all 256 ByteLevel base single-byte tokens (zero <unk> guarantee).
  - Keeps all special / added tokens and every `*_token_id` referenced in
    config.json, config.text_config, and generation_config.json.
  - Keeps printable ASCII (English, digits, AX roles, JSON/code), CJK Unified
    Ideographs + CJK/fullwidth punctuation + common UI symbols, and optional
    calibration token IDs.
  - Enforces full recursive BPE merge closure so every kept token tokenizes
    identically under the pruned tokenizer.
  - Pads kept vocab size to a multiple of 128 (capped at original vocab size)
    for GPU/ANE tensor-core alignment.
  - Remaps tokenizer.json, tokenizer_config.json, config.json,
    generation_config.json, input embeddings, and tied/untied lm_head weights.

Part B — Block-Influence Structured Decoder-Layer Pruning:
  - Measures mean BI_l = 1 - cos_sim(h_in, h_out) over non-padding tokens.
  - Removes chosen interior layers (never layer 0 or final layer), re-indexes
    attention/linear_attn `layer_idx` densely 0..L_new-1, and slices
    `layer_types` identically for hybrid Qwen3.5 models.

Run `--self-test` locally (pure Python stdlib, no torch/PIL required).
"""

from __future__ import annotations

import argparse
import copy
import json
import sys
from pathlib import Path
from typing import Any, Iterable, Mapping, Sequence

try:
    import torch
    import torch.nn as nn
    import torch.nn.functional as F
except ImportError:  # pragma: no cover - stdlib-only local verification
    torch = None  # type: ignore[assignment]
    nn = None  # type: ignore[assignment]
    F = None  # type: ignore[assignment]


UI_EXTRA_CHARS = set("—–…·⌘⌥⌃⇧↩→←↑↓•“”‘’×✓✔✕°±")


def bytes_to_unicode() -> dict[int, str]:
    """Exact GPT-2 / Qwen2 ByteLevel byte-to-unicode mapping."""
    bs = (
        list(range(ord("!"), ord("~") + 1))
        + list(range(ord("¡"), ord("¬") + 1))
        + list(range(ord("®"), ord("ÿ") + 1))
    )
    cs = bs[:]
    n = 0
    for b in range(256):
        if b not in bs:
            bs.append(b)
            cs.append(256 + n)
            n += 1
    return {b: chr(c) for b, c in zip(bs, cs)}


BYTE_TO_UNICODE = bytes_to_unicode()
UNICODE_TO_BYTE = {v: k for k, v in BYTE_TO_UNICODE.items()}


def _decode_bytelevel_token(tok_str: str) -> bytes | None:
    out = bytearray()
    for ch in tok_str:
        b = UNICODE_TO_BYTE.get(ch)
        if b is None:
            return None
        out.append(b)
    return bytes(out)


def _is_allowed_char(ch: str) -> bool:
    cp = ord(ch)
    if ch in ("\t", "\n", "\r"):
        return True
    if 0x20 <= cp <= 0x7E:  # printable ASCII (English, digits, AX roles, JSON/code)
        return True
    if 0x3000 <= cp <= 0x303F:  # CJK symbols and punctuation
        return True
    if 0x3400 <= cp <= 0x4DBF:  # CJK Unified Ideographs Extension A
        return True
    if 0x4E00 <= cp <= 0x9FFF:  # CJK Unified Ideographs
        return True
    if 0xFF00 <= cp <= 0xFFEF:  # Halfwidth and fullwidth forms
        return True
    if ch in UI_EXTRA_CHARS:
        return True
    return False


def _is_cjk_only_token(tok_str: str) -> bool:
    raw = _decode_bytelevel_token(tok_str)
    if raw is None:
        return False
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return False
    return bool(text) and all(
        (0x3400 <= ord(ch) <= 0x4DBF) or (0x4E00 <= ord(ch) <= 0x9FFF)
        for ch in text
    )


def _is_leading_space_cjk_token(tok_str: str) -> bool:
    """Match ByteLevel tokens starting with ASCII space followed by CJK chars/lead bytes.

    Qwen3-VL encodes CJK tokens following ASCII spaces (e.g. ``"click 本地"``,
    ``"find 排序"``) via ``b' ' + CJK`` or partial UTF-8 ByteLevel prefixes
    (e.g. ``b' \\xe6\\x8e'``, ``b' \\xe6\\x9d'``, ``b' \\xe5\\xa4'``). Keeping
    them prevents ``leading_space_cjk`` regressions when ``max_bpe_rank`` is set.
    """
    raw = _decode_bytelevel_token(tok_str)
    if raw is None or len(raw) < 2 or raw[0] != 0x20:
        return False
    tail = raw[1:]
    try:
        text = tail.decode("utf-8")
        return bool(text) and all(_is_allowed_char(ch) for ch in text) and any(
            (0x3000 <= ord(ch) <= 0x303F)
            or (0x3400 <= ord(ch) <= 0x4DBF)
            or (0x4E00 <= ord(ch) <= 0x9FFF)
            or (0xFF00 <= ord(ch) <= 0xFFEF)
            for ch in text
        )
    except UnicodeDecodeError:
        # Exact UTF-8 3-byte lead ranges: 0xE3 (U+3000..3FFF), 0xE4..0xE9 (U+4000..9FFF),
        # and 0xEF (fullwidth U+FF00..FFEF). Excludes Hangul (0xEA..0xED) & Indic (0xE0).
        if ((0xE3 <= tail[0] <= 0xE9) or tail[0] == 0xEF) and len(tail) <= 2:
            return len(tail) == 1 or (0x80 <= tail[1] <= 0xBF)
        return False


def _is_single_cjk_token(tok_str: str) -> bool:
    raw = _decode_bytelevel_token(tok_str)
    if raw is None:
        return False
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return False
    if len(text) != 1:
        return False
    cp = ord(text)
    return (0x3400 <= cp <= 0x4DBF) or (0x4E00 <= cp <= 0x9FFF)


def _is_single_byte_token(tok_str: str) -> bool:
    raw = _decode_bytelevel_token(tok_str)
    return raw is not None and len(raw) == 1


def _is_allowed_vocab_token(tok_str: str) -> bool:
    raw = _decode_bytelevel_token(tok_str)
    if raw is None:
        return False
    if len(raw) == 1:
        return True  # keep all 256 ByteLevel base single-byte tokens
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return False
    return bool(text) and all(_is_allowed_char(ch) for ch in text)


def _split_merge_pair(merge: str | Sequence[str]) -> tuple[str, str]:
    if isinstance(merge, str):
        parts = merge.split(" ")
        if len(parts) != 2:
            raise ValueError(f"Unexpected merge string format: {merge!r}")
        return parts[0], parts[1]
    if isinstance(merge, (list, tuple)) and len(merge) == 2:
        return str(merge[0]), str(merge[1])
    raise ValueError(f"Unexpected merge entry: {merge!r}")


def _collect_special_token_ids(obj: Any, out: set[int]) -> None:
    if isinstance(obj, Mapping):
        for k, v in obj.items():
            if isinstance(k, str) and (k.endswith("_token_id") or k.endswith("_token_ids")):
                if isinstance(v, bool):
                    continue
                if isinstance(v, int) and v >= 0:
                    out.add(v)
                elif isinstance(v, list):
                    for item in v:
                        if isinstance(item, int) and not isinstance(item, bool) and item >= 0:
                            out.add(item)
            else:
                _collect_special_token_ids(v, out)
    elif isinstance(obj, list):
        for item in obj:
            _collect_special_token_ids(item, out)


def _remap_token_id_fields(obj: Any, old_to_new: Mapping[int, int]) -> Any:
    if isinstance(obj, Mapping):
        new_d: dict[str, Any] = {}
        for k, v in obj.items():
            if isinstance(k, str) and (k.endswith("_token_id") or k.endswith("_token_ids")):
                if isinstance(v, int) and not isinstance(v, bool):
                    if v not in old_to_new:
                        raise KeyError(f"Special token field {k}={v} missing from kept vocab")
                    new_d[k] = old_to_new[v]
                elif isinstance(v, list):
                    remapped_list = []
                    for item in v:
                        if isinstance(item, int) and not isinstance(item, bool):
                            if item not in old_to_new:
                                raise KeyError(
                                    f"Special token field {k} item {item} missing from kept vocab"
                                )
                            remapped_list.append(old_to_new[item])
                        else:
                            remapped_list.append(item)
                    new_d[k] = remapped_list
                else:
                    new_d[k] = v
            else:
                new_d[k] = _remap_token_id_fields(v, old_to_new)
        return new_d
    if isinstance(obj, list):
        return [_remap_token_id_fields(x, old_to_new) for x in obj]
    return obj


def _build_merge_parents(
    merges: Sequence[str | Sequence[str]],
    vocab: Mapping[str, int],
) -> dict[int, tuple[int, int]]:
    """Map merged_token_id -> (left_id, right_id) using first (highest-rank) merge."""
    parents: dict[int, tuple[int, int]] = {}
    for entry in merges:
        left, right = _split_merge_pair(entry)
        merged = left + right
        if left in vocab and right in vocab and merged in vocab:
            mid = vocab[merged]
            if mid not in parents:
                parents[mid] = (vocab[left], vocab[right])
    return parents


def _expand_merge_closure(
    seed_ids: Iterable[int],
    parents: Mapping[int, tuple[int, int]],
) -> set[int]:
    kept = set(seed_ids)
    stack = list(kept)
    while stack:
        tid = stack.pop()
        pair = parents.get(tid)
        if pair is None:
            continue
        for p_id in pair:
            if p_id not in kept:
                kept.add(p_id)
                stack.append(p_id)
    return kept


def _pad_to_multiple(
    kept: set[int],
    parents: Mapping[int, tuple[int, int]],
    orig_vocab_size: int,
    multiple: int,
) -> set[int]:
    if multiple <= 1:
        return kept
    rem = len(kept) % multiple
    if rem == 0:
        return kept
    target = min(orig_vocab_size, len(kept) + (multiple - rem))
    # First pass: add lowest-ID unused tokens whose merge parents are already kept.
    candidates = [i for i in range(orig_vocab_size) if i not in kept]
    changed = True
    while len(kept) < target and changed:
        changed = False
        next_candidates = []
        for tid in candidates:
            if len(kept) >= target:
                next_candidates.append(tid)
                continue
            pair = parents.get(tid)
            if pair is None or (pair[0] in kept and pair[1] in kept):
                kept.add(tid)
                changed = True
            else:
                next_candidates.append(tid)
        candidates = next_candidates
    # Second pass (if still short): add smallest closure that fits, else grow and re-pad.
    if len(kept) < target:
        for tid in candidates:
            if len(kept) >= target:
                break
            closure = _expand_merge_closure([tid], parents) - kept
            if len(kept) + len(closure) <= target:
                kept.update(closure)
        if len(kept) % multiple != 0 and len(kept) < orig_vocab_size:
            for tid in candidates:
                if tid in kept:
                    continue
                kept.update(_expand_merge_closure([tid], parents))
                if len(kept) % multiple == 0 or len(kept) >= orig_vocab_size:
                    break
            if len(kept) % multiple != 0 and len(kept) < orig_vocab_size:
                return _pad_to_multiple(kept, parents, orig_vocab_size, multiple)
    return kept


def build_keep_token_ids(
    tokenizer_json: Mapping[str, Any],
    tokenizer_config: Mapping[str, Any] | None = None,
    config_json: Mapping[str, Any] | None = None,
    generation_config: Mapping[str, Any] | None = None,
    extra_keep_ids: Iterable[int] | None = None,
    align_multiple: int = 128,
    max_bpe_rank: int | None = None,
    keep_all_cjk: bool = True,
    max_cjk_bpe_rank: int | None = None,
    keep_leading_space_cjk: bool = True,
) -> tuple[list[int], dict[int, int]]:
    """Compute sorted `keep_old_ids` and `old_to_new` mapping."""
    model_section = tokenizer_json.get("model", {})
    vocab: Mapping[str, int] = model_section.get("vocab", {})
    merges: Sequence[str | Sequence[str]] = model_section.get("merges", [])

    id_to_tok: dict[int, str] = {int(tid): tok for tok, tid in vocab.items()}
    added_ids: set[int] = set()
    for entry in tokenizer_json.get("added_tokens", []):
        if isinstance(entry, Mapping) and isinstance(entry.get("id"), int):
            tid = entry["id"]
            added_ids.add(tid)
            if "content" in entry and tid not in id_to_tok:
                id_to_tok[tid] = str(entry["content"])

    if tokenizer_config:
        dec = tokenizer_config.get("added_tokens_decoder", {})
        if isinstance(dec, Mapping):
            for k in dec.keys():
                try:
                    added_ids.add(int(k))
                except (TypeError, ValueError):
                    pass

    special_ids: set[int] = set(added_ids)
    for cfg in (config_json, generation_config):
        if cfg is not None:
            _collect_special_token_ids(cfg, special_ids)

    orig_vocab_size = 0
    if id_to_tok:
        orig_vocab_size = max(id_to_tok.keys()) + 1
    if config_json:
        orig_vocab_size = max(orig_vocab_size, int(config_json.get("vocab_size", 0) or 0))
        tc = config_json.get("text_config")
        if isinstance(tc, Mapping):
            orig_vocab_size = max(orig_vocab_size, int(tc.get("vocab_size", 0) or 0))
    if special_ids:
        orig_vocab_size = max(orig_vocab_size, max(special_ids) + 1)

    seed: set[int] = set(special_ids)

    # Guarantee all 256 ByteLevel base single-byte tokens exist in seed.
    for b in range(256):
        ch = BYTE_TO_UNICODE[b]
        if ch in vocab:
            seed.add(int(vocab[ch]))

    # Keep allowed ASCII, CJK, UI symbol tokens (optionally capped by BPE rank).
    # In Qwen tokenizers, ~94% of pure-CJK multi-char tokens sit above rank 100k,
    # so `keep_all_cjk=True` prevents dropping Chinese words under `max_bpe_rank`.
    for tok, tid in vocab.items():
        tid_i = int(tid)
        if max_bpe_rank is None:
            if _is_allowed_vocab_token(tok):
                seed.add(tid_i)
        else:
            keep_cjk = (
                _is_cjk_only_token(tok)
                and (
                    (keep_all_cjk and max_cjk_bpe_rank is None)
                    or (max_cjk_bpe_rank is not None and tid_i < max_cjk_bpe_rank)
                )
            )
            keep_sp_cjk = keep_leading_space_cjk and _is_leading_space_cjk_token(tok)
            if (
                _is_single_byte_token(tok)
                or (tid_i < max_bpe_rank and _is_allowed_vocab_token(tok))
                or _is_single_cjk_token(tok)
                or keep_cjk
                or keep_sp_cjk
            ):
                seed.add(tid_i)

    if extra_keep_ids:
        for tid in extra_keep_ids:
            if 0 <= int(tid) < orig_vocab_size:
                seed.add(int(tid))

    parents = _build_merge_parents(merges, vocab)
    kept = _expand_merge_closure(seed, parents)
    kept = _pad_to_multiple(kept, parents, orig_vocab_size, align_multiple)

    # Filter out any bogus ID outside [0, orig_vocab_size).
    keep_old_ids = sorted(tid for tid in kept if 0 <= tid < orig_vocab_size)
    old_to_new = {old_id: new_id for new_id, old_id in enumerate(keep_old_ids)}

    # Assert closure and special-token invariants.
    for tid in special_ids:
        if tid not in old_to_new:
            raise AssertionError(f"Special token ID {tid} dropped during pruning!")
    for entry in merges:
        left, right = _split_merge_pair(entry)
        merged = left + right
        if left in vocab and right in vocab and merged in vocab:
            mid = vocab[merged]
            if mid in old_to_new:
                if vocab[left] not in old_to_new or vocab[right] not in old_to_new:
                    raise AssertionError(
                        f"Merge closure violated for {merged!r} <- ({left!r}, {right!r})"
                    )
    return keep_old_ids, old_to_new


def prune_bpe_tokenizer_files(
    src_dir: str | Path,
    dst_dir: str | Path,
    extra_keep_ids: Iterable[int] | None = None,
    align_multiple: int = 128,
    max_bpe_rank: int | None = None,
    keep_all_cjk: bool = True,
    max_cjk_bpe_rank: int | None = None,
    keep_leading_space_cjk: bool = True,
) -> tuple[list[int], dict[int, int], dict[str, Any]]:
    """Prune tokenizer/config JSON files from src_dir into dst_dir."""
    src = Path(src_dir)
    dst = Path(dst_dir)
    dst.mkdir(parents=True, exist_ok=True)

    tok_json = json.loads((src / "tokenizer.json").read_text(encoding="utf-8"))
    tok_cfg_path = src / "tokenizer_config.json"
    tok_cfg = json.loads(tok_cfg_path.read_text(encoding="utf-8")) if tok_cfg_path.exists() else None
    cfg_path = src / "config.json"
    cfg_json = json.loads(cfg_path.read_text(encoding="utf-8")) if cfg_path.exists() else None
    gen_path = src / "generation_config.json"
    gen_json = json.loads(gen_path.read_text(encoding="utf-8")) if gen_path.exists() else None

    keep_old_ids, old_to_new = build_keep_token_ids(
        tok_json,
        tokenizer_config=tok_cfg,
        config_json=cfg_json,
        generation_config=gen_json,
        extra_keep_ids=extra_keep_ids,
        align_multiple=align_multiple,
        max_bpe_rank=max_bpe_rank,
        keep_all_cjk=keep_all_cjk,
        max_cjk_bpe_rank=max_cjk_bpe_rank,
        keep_leading_space_cjk=keep_leading_space_cjk,
    )

    # Rewrite tokenizer.json
    new_tok = copy.deepcopy(tok_json)
    old_vocab: dict[str, int] = tok_json["model"]["vocab"]
    new_vocab: dict[str, int] = {}
    for tok, old_id in sorted(old_vocab.items(), key=lambda kv: kv[1]):
        if old_id in old_to_new:
            new_vocab[tok] = old_to_new[old_id]
    new_tok["model"]["vocab"] = new_vocab

    new_merges = []
    for entry in tok_json["model"].get("merges", []):
        left, right = _split_merge_pair(entry)
        merged = left + right
        if left in new_vocab and right in new_vocab and merged in new_vocab:
            new_merges.append(entry)
    new_tok["model"]["merges"] = new_merges

    if "added_tokens" in new_tok:
        new_added = []
        for entry in new_tok["added_tokens"]:
            oid = entry.get("id")
            if isinstance(oid, int) and oid in old_to_new:
                e2 = dict(entry)
                e2["id"] = old_to_new[oid]
                new_added.append(e2)
        new_tok["added_tokens"] = new_added

    (dst / "tokenizer.json").write_text(
        json.dumps(new_tok, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )

    # Rewrite tokenizer_config.json
    if tok_cfg is not None:
        new_tok_cfg = copy.deepcopy(tok_cfg)
        if isinstance(tok_cfg.get("added_tokens_decoder"), Mapping):
            new_dec: dict[str, Any] = {}
            for k, v in sorted(tok_cfg["added_tokens_decoder"].items(), key=lambda kv: int(kv[0])):
                oid = int(k)
                if oid in old_to_new:
                    new_dec[str(old_to_new[oid])] = v
            new_tok_cfg["added_tokens_decoder"] = new_dec
        (dst / "tokenizer_config.json").write_text(
            json.dumps(new_tok_cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )

    new_vocab_size = len(keep_old_ids)

    # Rewrite config.json
    if cfg_json is not None:
        new_cfg = _remap_token_id_fields(cfg_json, old_to_new)
        if "vocab_size" in new_cfg:
            new_cfg["vocab_size"] = new_vocab_size
        if isinstance(new_cfg.get("text_config"), dict):
            new_cfg["text_config"]["vocab_size"] = new_vocab_size
        (dst / "config.json").write_text(
            json.dumps(new_cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )

    # Rewrite generation_config.json
    if gen_json is not None:
        new_gen = _remap_token_id_fields(gen_json, old_to_new)
        (dst / "generation_config.json").write_text(
            json.dumps(new_gen, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )

    orig_vocab_size = max(
        max(old_vocab.values(), default=-1) + 1,
        int((cfg_json or {}).get("vocab_size", 0) or 0),
        int(((cfg_json or {}).get("text_config") or {}).get("vocab_size", 0) or 0),
    )
    stats = {
        "orig_vocab_size": orig_vocab_size,
        "new_vocab_size": new_vocab_size,
        "dropped_tokens": orig_vocab_size - new_vocab_size,
        "vocab_reduction_pct": round(
            100.0 * (orig_vocab_size - new_vocab_size) / max(1, orig_vocab_size), 2
        ),
        "orig_merges": len(tok_json["model"].get("merges", [])),
        "new_merges": len(new_merges),
    }
    return keep_old_ids, old_to_new, stats


def _remap_config_object(cfg: Any, old_to_new: Mapping[int, int], new_vocab_size: int | None) -> None:
    if cfg is None:
        return
    for attr in list(vars(cfg).keys()):
        if not (attr.endswith("_token_id") or attr.endswith("_token_ids")):
            continue
        val = getattr(cfg, attr)
        if isinstance(val, int) and not isinstance(val, bool) and val in old_to_new:
            setattr(cfg, attr, old_to_new[val])
        elif isinstance(val, list):
            setattr(
                cfg,
                attr,
                [old_to_new[x] if isinstance(x, int) and not isinstance(x, bool) and x in old_to_new else x for x in val],
            )
    if new_vocab_size is not None and hasattr(cfg, "vocab_size"):
        setattr(cfg, "vocab_size", new_vocab_size)


def prune_vlm_embeddings(
    model: Any,
    keep_old_ids: Sequence[int],
    old_to_new: Mapping[int, int],
) -> dict[str, Any]:
    """Slice model input embeddings and lm_head (tied or untied) in place."""
    if torch is None:
        raise RuntimeError("torch is required for prune_vlm_embeddings")

    idx = torch.tensor(list(keep_old_ids), dtype=torch.long)
    new_vocab_size = len(keep_old_ids)

    in_emb = model.get_input_embeddings()
    if in_emb is None:
        raise ValueError("Model returned None for get_input_embeddings()")
    old_vocab_size, hidden_size = in_emb.weight.shape
    tied = bool(getattr(model.config, "tie_word_embeddings", False))
    tc = getattr(model.config, "text_config", None)
    if tc is not None and hasattr(tc, "tie_word_embeddings"):
        tied = tied or bool(tc.tie_word_embeddings)

    new_in_weight = in_emb.weight.data[idx.to(in_emb.weight.device)].clone()
    new_in = nn.Embedding(
        num_embeddings=new_vocab_size,
        embedding_dim=hidden_size,
        padding_idx=old_to_new.get(in_emb.padding_idx) if in_emb.padding_idx is not None else None,
        dtype=new_in_weight.dtype,
        device=new_in_weight.device,
    )
    new_in.weight.data.copy_(new_in_weight)
    model.set_input_embeddings(new_in)

    out_emb = model.get_output_embeddings()
    if tied:
        model.tie_weights()
        out_emb = model.get_output_embeddings()
        if out_emb is not None and out_emb.weight.shape[0] != new_vocab_size:
            new_out = nn.Linear(
                hidden_size, new_vocab_size, bias=out_emb.bias is not None,
                dtype=new_in_weight.dtype, device=new_in_weight.device,
            )
            new_out.weight = new_in.weight
            if out_emb.bias is not None:
                new_out.bias.data.copy_(out_emb.bias.data[idx.to(out_emb.bias.device)])
            model.set_output_embeddings(new_out)
    elif out_emb is not None:
        dev = out_emb.weight.device
        idx_dev = idx.to(dev)
        new_out = nn.Linear(
            out_emb.in_features, new_vocab_size, bias=out_emb.bias is not None,
            dtype=out_emb.weight.dtype, device=dev,
        )
        new_out.weight.data.copy_(out_emb.weight.data[idx_dev])
        if out_emb.bias is not None:
            new_out.bias.data.copy_(out_emb.bias.data[idx_dev])
        model.set_output_embeddings(new_out)

    _remap_config_object(model.config, old_to_new, new_vocab_size)
    if tc is not None:
        _remap_config_object(tc, old_to_new, new_vocab_size)
    gen_cfg = getattr(model, "generation_config", None)
    if gen_cfg is not None:
        _remap_config_object(gen_cfg, old_to_new, None)

    saved_params = (old_vocab_size - new_vocab_size) * hidden_size * (1 if tied else 2)
    return {
        "old_vocab_size": old_vocab_size,
        "new_vocab_size": new_vocab_size,
        "hidden_size": hidden_size,
        "tied": tied,
        "saved_params": saved_params,
    }


def verify_vocab_prune_logits(
    orig_logits: Any,
    pruned_logits: Any,
    keep_old_ids: Sequence[int],
    atol: float = 1e-2,
) -> float:
    """Assert pruned logits match sliced original logits at the final position."""
    if torch is None:
        raise RuntimeError("torch is required for verify_vocab_prune_logits")
    idx = torch.tensor(list(keep_old_ids), dtype=torch.long, device=orig_logits.device)
    sliced = orig_logits[..., idx].float()
    pruned = pruned_logits.float().to(sliced.device)
    max_diff = float((sliced - pruned).abs().max().item())
    if max_diff > atol:
        raise AssertionError(f"Pruned logit max_diff={max_diff:.5f} exceeds atol={atol}")
    return max_diff


def _locate_decoder_layers(model: Any) -> tuple[Any, Any, str]:
    """Find (parent_module, layers_ModuleList, attr_name) across Qwen3-VL / Qwen3.5."""
    candidates = [
        ("model.language_model", "layers"),
        ("base_model.model.model.language_model", "layers"),
        ("language_model.model", "layers"),
        ("language_model", "layers"),
        ("model", "layers"),
    ]
    for parent_path, attr in candidates:
        obj = model
        ok = True
        for part in parent_path.split("."):
            if not hasattr(obj, part):
                ok = False
                break
            obj = getattr(obj, part)
        if ok and hasattr(obj, attr):
            layers = getattr(obj, attr)
            if isinstance(layers, Sequence) or (nn is not None and isinstance(layers, nn.ModuleList)):
                return obj, layers, attr
    raise ValueError(f"Could not locate decoder layers on {type(model).__name__}")


def compute_layer_bi_scores(
    model: Any,
    batches: Iterable[Mapping[str, Any]],
) -> list[tuple[int, float]]:
    """Compute Block Influence BI_l = 1 - E[cos_sim(h_in, h_out)] per decoder layer."""
    if torch is None:
        raise RuntimeError("torch is required for compute_layer_bi_scores")
    _, layers, _ = _locate_decoder_layers(model)
    sums = [0.0 for _ in range(len(layers))]
    counts = [0 for _ in range(len(layers))]
    handles = []

    def make_hook(li: int):
        def _hook(_mod, inputs, output):
            h_in = inputs[0] if isinstance(inputs, tuple) else inputs
            h_out = output[0] if isinstance(output, tuple) else output
            if not (torch.is_tensor(h_in) and torch.is_tensor(h_out)) or h_in.shape != h_out.shape:
                return
            x = h_in.detach().float().reshape(-1, h_in.shape[-1])
            y = h_out.detach().float().reshape(-1, h_out.shape[-1])
            cos = F.cosine_similarity(x, y, dim=-1, eps=1e-6)
            bi = (1.0 - cos).clamp(min=0.0, max=2.0)
            sums[li] += float(bi.sum().item())
            counts[li] += int(bi.numel())
        return _hook

    for i, layer in enumerate(layers):
        handles.append(layer.register_forward_hook(make_hook(i)))

    model.eval()
    try:
        with torch.no_grad():
            for batch in batches:
                batch_dev = {k: v.to(model.device) if hasattr(v, "to") else v for k, v in batch.items()}
                model(**batch_dev)
    finally:
        for h in handles:
            h.remove()

    scores = [(i, sums[i] / counts[i] if counts[i] > 0 else 1.0) for i in range(len(layers))]
    return sorted(scores, key=lambda kv: kv[1])


def _get_text_config(model: Any) -> Any:
    cfg = getattr(model, "config", None)
    if cfg is None:
        return None
    return getattr(cfg, "text_config", cfg)


def prune_decoder_layers(model: Any, drop_indices: Iterable[int]) -> dict[str, Any]:
    """Delete specified interior decoder layers and re-index densely 0..L_new-1."""
    parent, layers, attr = _locate_decoder_layers(model)
    orig_n = len(layers)
    drop_set = {int(i) for i in drop_indices}
    for i in drop_set:
        if i <= 0 or i >= orig_n - 1:
            raise ValueError(f"Refusing to drop boundary layer {i} (orig_n={orig_n})")
        if i < 0 or i >= orig_n:
            raise ValueError(f"Layer index {i} out of range [0, {orig_n - 1}]")

    keep_indices = [i for i in range(orig_n) if i not in drop_set]
    kept_layers = [layers[i] for i in keep_indices]
    for new_i, layer in enumerate(kept_layers):
        if hasattr(layer, "layer_idx"):
            layer.layer_idx = new_i
        for sub_name in ("self_attn", "linear_attn"):
            sub = getattr(layer, sub_name, None)
            if sub is not None and hasattr(sub, "layer_idx"):
                sub.layer_idx = new_i

    if nn is not None and isinstance(layers, nn.ModuleList):
        setattr(parent, attr, nn.ModuleList(kept_layers))
    else:
        setattr(parent, attr, kept_layers)

    tc = _get_text_config(model)
    if tc is not None:
        tc.num_hidden_layers = len(kept_layers)
        if getattr(tc, "layer_types", None) is not None and len(tc.layer_types) == orig_n:
            tc.layer_types = [tc.layer_types[i] for i in keep_indices]

    return {
        "orig_layers": orig_n,
        "new_layers": len(kept_layers),
        "dropped_indices": sorted(drop_set),
        "kept_indices": keep_indices,
    }


def _run_self_test() -> None:
    import tempfile

    # Build a synthetic ByteLevel BPE tokenizer mimicking Qwen3-VL / Qwen3.5.
    vocab: dict[str, int] = {}
    for b in range(256):
        vocab[BYTE_TO_UNICODE[b]] = len(vocab)

    def _tok_str(text: str) -> str:
        return "".join(BYTE_TO_UNICODE[b] for b in text.encode("utf-8"))

    # Add ASCII, CJK, multi-step merge chains, and Arabic/Cyrillic distractors.
    extras = [
        _tok_str("cl"),
        _tok_str("ic"),
        _tok_str("click"),  # merged from ("cl", "ic") -> "clic", then ("clic", "k")
        _tok_str("clic"),
        _tok_str("搜"),
        _tok_str("索"),
        _tok_str("搜索"),
        _tok_str("点"),
        _tok_str("击"),
        _tok_str("点击"),
    ]
    # Add filler foreign tokens first so alignment padding doesn't pull in named distractors.
    for i in range(180):
        extras.append(_tok_str(f"Щ{i}"))
    extras.extend([
        _tok_str("مرحبا"),  # Arabic distractor (should be dropped)
        _tok_str("Привет"),  # Cyrillic distractor (should be dropped)
        _tok_str("こんにちは"),  # Japanese kana distractor (should be dropped)
    ])

    for t in extras:
        if t not in vocab:
            vocab[t] = len(vocab)

    # Special tokens (like Qwen3-VL added tokens outside model.vocab too!)
    im_end_id = len(vocab)
    vocab["<|im_end|>"] = im_end_id
    endoftext_id = len(vocab)
    vocab["<|endoftext|>"] = endoftext_id
    # Added token stored ONLY in added_tokens (not in model.vocab)
    image_pad_id = endoftext_id + 1
    vision_start_id = endoftext_id + 2
    vision_end_id = endoftext_id + 3
    video_pad_id = endoftext_id + 4
    total_vocab = video_pad_id + 1

    merges_mixed = [
        f"{_tok_str('cl')} {_tok_str('ic')}",  # string format
        [_tok_str("clic"), _tok_str("k")],     # list format
        f"{_tok_str('搜')} {_tok_str('索')}",
        [_tok_str("点"), _tok_str("击")],
    ]

    tok_json = {
        "model": {"type": "BPE", "vocab": vocab, "merges": merges_mixed},
        "added_tokens": [
            {"id": im_end_id, "content": "<|im_end|>", "special": True},
            {"id": endoftext_id, "content": "<|endoftext|>", "special": True},
            {"id": image_pad_id, "content": "<|image_pad|>", "special": True},
            {"id": vision_start_id, "content": "<|vision_start|>", "special": True},
            {"id": vision_end_id, "content": "<|vision_end|>", "special": True},
            {"id": video_pad_id, "content": "<|video_pad|>", "special": True},
        ],
    }
    tok_cfg = {
        "tokenizer_class": "Qwen2Tokenizer",
        "added_tokens_decoder": {
            str(im_end_id): {"content": "<|im_end|>", "special": True},
            str(image_pad_id): {"content": "<|image_pad|>", "special": True},
        },
    }
    cfg_json = {
        "architectures": ["Qwen3_5ForConditionalGeneration"],
        "tie_word_embeddings": True,
        "vocab_size": total_vocab,
        "image_token_id": image_pad_id,
        "video_token_id": video_pad_id,
        "vision_start_token_id": vision_start_id,
        "vision_end_token_id": vision_end_id,
        "text_config": {
            "vocab_size": total_vocab,
            "bos_token_id": endoftext_id,
            "eos_token_id": [im_end_id, endoftext_id],
            "num_hidden_layers": 6,
            "layer_types": ["linear_attention", "linear_attention", "full_attention", "linear_attention", "linear_attention", "full_attention"],
        },
    }
    gen_json = {
        "bos_token_id": endoftext_id,
        "eos_token_id": [im_end_id, endoftext_id],
        "pad_token_id": endoftext_id,
    }

    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / "src"
        dst = Path(tmp) / "dst"
        src.mkdir()
        (src / "tokenizer.json").write_text(json.dumps(tok_json, ensure_ascii=False), encoding="utf-8")
        (src / "tokenizer_config.json").write_text(json.dumps(tok_cfg, ensure_ascii=False), encoding="utf-8")
        (src / "config.json").write_text(json.dumps(cfg_json, ensure_ascii=False), encoding="utf-8")
        (src / "generation_config.json").write_text(json.dumps(gen_json, ensure_ascii=False), encoding="utf-8")

        keep_old_ids, old_to_new, stats = prune_bpe_tokenizer_files(src, dst, align_multiple=128)
        assert stats["new_vocab_size"] < stats["orig_vocab_size"], stats
        assert stats["new_vocab_size"] % 128 == 0, stats

        new_tok = json.loads((dst / "tokenizer.json").read_text(encoding="utf-8"))
        new_tok_cfg = json.loads((dst / "tokenizer_config.json").read_text(encoding="utf-8"))
        new_cfg = json.loads((dst / "config.json").read_text(encoding="utf-8"))
        new_gen = json.loads((dst / "generation_config.json").read_text(encoding="utf-8"))

        new_vocab = new_tok["model"]["vocab"]
        # ASCII, CJK, and multi-step merge chain preserved.
        for must_have in ("click", "clic", "cl", "ic", "搜索", "点击"):
            assert _tok_str(must_have) in new_vocab, f"Missing kept token {must_have!r}"
        # Foreign distractors dropped.
        for must_drop in ("مرحبا", "Привет", "こんにちは"):
            assert _tok_str(must_drop) not in new_vocab, f"Distractor kept: {must_drop!r}"
        # Merge closure invariant on output file.
        assert len(new_tok["model"]["merges"]) == 4, new_tok["model"]["merges"]
        for entry in new_tok["model"]["merges"]:
            l, r = _split_merge_pair(entry)
            assert l in new_vocab and r in new_vocab and (l + r) in new_vocab
        # Special token IDs remapped accurately across all 4 files (int and list[int]).
        assert new_cfg["vocab_size"] == len(keep_old_ids)
        assert new_cfg["text_config"]["vocab_size"] == len(keep_old_ids)
        assert new_cfg["image_token_id"] == old_to_new[image_pad_id]
        assert new_cfg["video_token_id"] == old_to_new[video_pad_id]
        assert new_cfg["vision_start_token_id"] == old_to_new[vision_start_id]
        assert new_cfg["vision_end_token_id"] == old_to_new[vision_end_id]
        assert new_cfg["text_config"]["eos_token_id"] == [old_to_new[im_end_id], old_to_new[endoftext_id]]
        assert new_gen["eos_token_id"] == [old_to_new[im_end_id], old_to_new[endoftext_id]]
        assert str(old_to_new[image_pad_id]) in new_tok_cfg["added_tokens_decoder"]
        assert str(old_to_new[im_end_id]) in new_tok_cfg["added_tokens_decoder"]
        added_map = {e["content"]: e["id"] for e in new_tok["added_tokens"]}
        assert added_map["<|image_pad|>"] == old_to_new[image_pad_id]
        assert added_map["<|im_end|>"] == old_to_new[im_end_id]

    # Mock layer-list + hybrid layer_types pruning test (no torch needed).
    class _Sub:
        def __init__(self, idx: int):
            self.layer_idx = idx

    class _Layer:
        def __init__(self, idx: int, kind: str):
            self.layer_idx = idx
            if kind == "full_attention":
                self.self_attn = _Sub(idx)
            else:
                self.linear_attn = _Sub(idx)

    class _TextCfg:
        def __init__(self):
            self.layer_types = [
                "linear_attention", "linear_attention", "full_attention",
                "linear_attention", "linear_attention", "full_attention",
            ]
            self.num_hidden_layers = 6

    class _LM:
        def __init__(self, lt):
            self.layers = [_Layer(i, k) for i, k in enumerate(lt)]

    class _Inner:
        def __init__(self, lt):
            self.language_model = _LM(lt)

    class _Model:
        def __init__(self):
            self.config = type("Cfg", (), {"text_config": _TextCfg()})()
            self.model = _Inner(self.config.text_config.layer_types)

    m = _Model()
    info = prune_decoder_layers(m, [1, 4])
    assert info["new_layers"] == 4, info
    assert m.config.text_config.num_hidden_layers == 4
    assert m.config.text_config.layer_types == [
        "linear_attention", "full_attention", "linear_attention", "full_attention"
    ]
    for idx_i, layer in enumerate(m.model.language_model.layers):
        assert layer.layer_idx == idx_i
        sub = getattr(layer, "self_attn", None) or getattr(layer, "linear_attn")
        assert sub.layer_idx == idx_i

    # Boundary layer drop must raise ValueError.
    for bad in (0, 3):
        try:
            prune_decoder_layers(m, [bad])
            raise AssertionError(f"Expected ValueError dropping boundary layer {bad}")
        except ValueError:
            pass

    print("SELF-TEST PASSED:", json.dumps(stats, ensure_ascii=False))
    print("LAYER-PRUNE TEST PASSED:", json.dumps(info, ensure_ascii=False))

    # Leading-space CJK + partial UTF-8 ByteLevel prefix test under max_bpe_rank.
    sp_cjk_tok = _tok_str(" 搜索")
    partial_cjk_tok = "".join(BYTE_TO_UNICODE[b] for b in b" \xe6\x8e")
    sp_ru_tok = _tok_str(" Привет")
    sp_ar_tok = _tok_str(" مرحبا")
    sp_vocab = {BYTE_TO_UNICODE[b]: b for b in range(256)}
    for i in range(40):
        sp_vocab[_tok_str(f"x{i}")] = len(sp_vocab)
    sp_vocab[sp_cjk_tok] = len(sp_vocab)
    sp_vocab[partial_cjk_tok] = len(sp_vocab)
    sp_vocab[sp_ru_tok] = len(sp_vocab)
    sp_vocab[sp_ar_tok] = len(sp_vocab)
    sp_tok_json = {"model": {"type": "BPE", "vocab": sp_vocab, "merges": []}, "added_tokens": []}
    sp_keep, _ = build_keep_token_ids(
        sp_tok_json, align_multiple=1, max_bpe_rank=260, keep_all_cjk=True, keep_leading_space_cjk=True
    )
    sp_keep_set = set(sp_keep)
    assert sp_vocab[sp_cjk_tok] in sp_keep_set, "Leading-space CJK token dropped!"
    assert sp_vocab[partial_cjk_tok] in sp_keep_set, "Partial UTF-8 leading-space CJK prefix dropped!"
    assert sp_vocab[sp_ru_tok] not in sp_keep_set, "Russian leading-space token kept!"
    assert sp_vocab[sp_ar_tok] not in sp_keep_set, "Arabic leading-space token kept!"
    print("LEADING-SPACE-CJK TEST PASSED")


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Glider V3.5 lossless vocab & BI layer pruning toolkit")
    parser.add_argument("--self-test", action="store_true", help="Run pure-stdlib unit tests")
    args = parser.parse_args(argv)
    if args.self_test:
        _run_self_test()
        return 0
    parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
