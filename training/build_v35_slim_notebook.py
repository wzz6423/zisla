#!/usr/bin/env python3
"""Generate self-contained Glider Expert V3.5 Weight-Slimming Champion Colab notebook."""

import json
import sys
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
OUT_DIR = BASE_DIR / "notebooks"
OUT_DIR.mkdir(parents=True, exist_ok=True)
sys.path.insert(0, str(BASE_DIR))
import build_v3_notebooks as v3  # noqa: E402

SLIM_SRC = (BASE_DIR / "glider_weight_slim.py").read_text(encoding="utf-8").split('if __name__ == "__main__":')[0]

CELL_1 = r'''# Cell 1: Config, install dependencies, and GPU check
MODEL_ID = "mPLUG/GUI-Owl-1.5-2B-Instruct"
RUN_TAG = "gui-owl-2b-v35-slim"
MAX_OPT_STEPS = 400
RECOVERY_STEPS = 140
LORA_R = 32
LORA_ALPHA = 64
LEARNING_RATE = 1.5e-4
RECOVERY_LR = 1.2e-4
DROP_N_LAYERS = 4
GRAD_ACCUM = 16
SEED = 42
TRAIN_MAX_PIXELS = 458752
EVAL_MAX_PIXELS = 655360

import subprocess, sys
pkgs = [
    "transformers>=5.0.0",
    "peft>=0.15.0",
    "accelerate>=1.3.0",
    "datasets>=3.0.0",
    "safetensors>=0.5.0",
    "pillow>=10.0.0",
    "huggingface-hub>=0.28.0",
]
subprocess.check_call([sys.executable, "-m", "pip", "install", "-q", "-U"] + pkgs)

import torch, transformers, peft, datasets
assert torch.cuda.is_available(), "CUDA GPU is required!"
gpu_name = torch.cuda.get_device_name(0)
vram_gb = torch.cuda.get_device_properties(0).total_memory / (1024**3)
print(f"RUN_TAG={RUN_TAG} MODEL_ID={MODEL_ID}")
print(f"GPU={gpu_name} VRAM={vram_gb:.1f}GB bf16={torch.cuda.is_bf16_supported()}")
print(f"torch={torch.__version__} transformers={transformers.__version__} peft={peft.__version__} datasets={datasets.__version__}")
'''

CELL_3 = (
    v3.CELL_DATASET
    + r'''
random.seed(SEED)
ground_train, ground_test, ax_train, ax_test, verify_train = build_real_screen2ax_splits(seed=SEED)
g_dec_tr, g_rt_tr, g_dp_tr, g_vf_tr = _build_bilingual_split("train", seed=SEED + 1)
g_dec_te, g_rt_te, g_dp_te, g_vf_te = _build_bilingual_split("test", seed=SEED + 101)
glider_test = (g_dec_te, g_rt_te, g_dp_te, g_vf_te)

train_samples = ground_train + ax_train + verify_train + g_dec_tr + g_rt_tr + g_dp_tr + g_vf_tr
random.Random(SEED).shuffle(train_samples)

for tok in TEST_SONGS_ZH + TEST_SONGS_EN + TEST_APPS_ZH + TEST_APPS_EN:
    for r in g_dec_tr + g_rt_tr + g_dp_tr + g_vf_tr:
        txt = json.dumps(r["messages"], ensure_ascii=False)
        assert tok not in txt, f"Leakage detected: {tok!r} in train!"

print("Train breakdown:", Counter(s["kind"] for s in train_samples), "TOTAL:", len(train_samples))
print("Bilingual test:", len(g_dec_te), len(g_rt_te), len(g_dp_te), len(g_vf_te))
ss_data = load_screenspot_v2()
'''
)

CELL_4 = (
    "# Cell 4: Self-contained glider_weight_slim toolkit + sanity self-test\n"
    + SLIM_SRC
    + "\n_run_self_test()\n"
)

CELL_5 = r'''# Cell 5: Load 2B in BF16/FP16, train r=32 400 steps, merge LoRA, and evaluate Stage 1 (28L full vocab)
import math, shutil, time
import torch.nn as nn
from transformers import AutoProcessor, AutoModelForImageTextToText
from peft import LoraConfig, get_peft_model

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
        if ("visual" in low or "vision" in low) and ("merger" not in low and "proj" not in low):
            continue
        if "lm_head" in low:
            continue
        leaf = name.split(".")[-1]
        if leaf in CANDIDATE_MODULES:
            matched.add(leaf)
    return sorted(matched)

def build_sft_tensors(processor, sample):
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

def run_lora_sft(model, processor, samples, opt_steps, lr, lora_r, lora_alpha, seed, tag):
    targets = find_lora_targets(model)
    print(f"[{tag}] LoRA targets: {targets} (r={lora_r}, alpha={lora_alpha}, steps={opt_steps}, lr={lr})", flush=True)
    assert targets, "No LoRA target modules matched!"
    lora_cfg = LoraConfig(
        r=lora_r, lora_alpha=lora_alpha, lora_dropout=0.05,
        bias="none", target_modules=targets, task_type="CAUSAL_LM",
    )
    peft_model = get_peft_model(model, lora_cfg)
    peft_model.enable_input_require_grads()
    peft_model.gradient_checkpointing_enable(gradient_checkpointing_kwargs={"use_reentrant": False})
    peft_model.config.use_cache = False
    peft_model.print_trainable_parameters()

    sample_text = next(s for s in samples if not s.get("has_image"))
    sample_img = next(s for s in samples if s.get("has_image"))
    for stag, s in [("text", sample_text), ("image", sample_img)]:
        bc, plen = build_sft_tensors(processor, s)
        lbls = bc["labels"][0]
        assert torch.all(lbls[:plen] == -100), f"{stag}: prompt not masked!"
        dec = processor.tokenizer.decode(lbls[plen:][lbls[plen:] != -100], skip_special_tokens=True).strip()
        assert s["answer"] in dec, f"{stag}: decoded={dec!r} missing {s['answer']!r}"
        print(f"[{tag}] Mask check OK [{stag}]: prompt={plen} total={len(lbls)} target={dec!r}", flush=True)

    trainable_params = [p for p in peft_model.parameters() if p.requires_grad]
    optimizer = torch.optim.AdamW(trainable_params, lr=lr, weight_decay=0.01)

    total_micro = opt_steps * GRAD_ACCUM
    warmup = max(4, int(opt_steps * 0.05))
    rng_tr = random.Random(seed)
    order = []
    while len(order) < total_micro:
        epoch_idx = list(range(len(samples)))
        rng_tr.shuffle(epoch_idx)
        order.extend(epoch_idx)
    order = order[:total_micro]

    def get_lr(step):
        if step < warmup:
            return lr * (step + 1) / warmup
        prog = (step - warmup) / max(1, opt_steps - warmup)
        return lr * 0.5 * (1.0 + math.cos(math.pi * min(1.0, prog)))

    if hasattr(processor.image_processor, "max_pixels"):
        processor.image_processor.max_pixels = TRAIN_MAX_PIXELS

    peft_model.train()
    optimizer.zero_grad(set_to_none=True)
    t0 = time.perf_counter()
    loss_win, hist, done_steps = [], [], 0

    for micro_idx, s_idx in enumerate(order):
        sample = samples[s_idx]
        batch, _ = build_sft_tensors(processor, sample)
        batch = {k: v.to(peft_model.device) if hasattr(v, "to") else v for k, v in batch.items()}
        if batch["input_ids"].shape[-1] > 2048 and not sample.get("has_image"):
            continue
        out = peft_model(**batch)
        if not torch.isfinite(out.loss):
            print(f"WARN [{tag}]: non-finite loss skipped at micro={micro_idx}", flush=True)
            continue
        (out.loss / GRAD_ACCUM).backward()
        loss_win.append(float(out.loss.detach().cpu()))
        if (micro_idx + 1) % GRAD_ACCUM == 0:
            cur_lr = get_lr(done_steps)
            for pg in optimizer.param_groups:
                pg["lr"] = cur_lr
            torch.nn.utils.clip_grad_norm_(trainable_params, 1.0)
            optimizer.step()
            optimizer.zero_grad(set_to_none=True)
            done_steps += 1
            if done_steps == 1 or done_steps % 40 == 0 or done_steps == opt_steps:
                avg_l = sum(loss_win) / max(1, len(loss_win))
                el = time.perf_counter() - t0
                hist.append({"step": done_steps, "loss": round(avg_l, 4), "lr": round(cur_lr, 7), "elapsed_s": round(el, 1)})
                print(f"  [{tag}] step {done_steps:03d}/{opt_steps}  loss={avg_l:.4f}  lr={cur_lr:.2e}  elapsed={el:.0f}s", flush=True)
                loss_win.clear()

    train_s = round(time.perf_counter() - t0, 1)
    peft_model.config.use_cache = True
    merged = peft_model.merge_and_unload()
    del optimizer, trainable_params
    if torch.cuda.is_available():
        torch.cuda.empty_cache()
    print(f"[{tag}] Done in {train_s}s ({done_steps} steps), LoRA merged.", flush=True)
    return merged, hist, train_s, done_steps

def model_size_stats(model, label):
    total_p = sum(p.numel() for p in model.parameters())
    emb = model.get_input_embeddings()
    emb_p = emb.weight.numel() if emb is not None else 0
    non_emb_p = max(0, total_p - emb_p)
    # Realistic mobile estimate: INT4 linear weights (~0.55 B/param w/ scales) + INT8 embeddings (~1.0 B/param)
    est_int4_mb = round((non_emb_p * 0.55 + emb_p * 1.0) / 1e6, 1)
    bf16_mb = round((total_p * 2.0) / 1e6, 1)
    v_size = emb.weight.shape[0] if emb is not None else 0
    _, layers, _ = _locate_decoder_layers(model)
    info = {
        "label": label, "total_params": int(total_p), "embed_params": int(emb_p),
        "vocab_size": int(v_size), "num_layers": int(len(layers)),
        "bf16_mb": bf16_mb, "est_int4_mb": est_int4_mb,
    }
    print(f"[SIZE] {label}: params={total_p:,} vocab={v_size} layers={len(layers)} bf16={bf16_mb}MB est_int4+int8emb={est_int4_mb}MB", flush=True)
    return info

processor = AutoProcessor.from_pretrained(MODEL_ID, trust_remote_code=False)
if hasattr(processor, "image_processor"):
    if hasattr(processor.image_processor, "min_pixels"):
        processor.image_processor.min_pixels = 65536
    if hasattr(processor.image_processor, "max_pixels"):
        processor.image_processor.max_pixels = TRAIN_MAX_PIXELS
if processor.tokenizer.pad_token_id is None:
    processor.tokenizer.pad_token_id = processor.tokenizer.eos_token_id

load_dtype = torch.bfloat16 if (vram_gb >= 20 and torch.cuda.is_bf16_supported()) else torch.float16
model = AutoModelForImageTextToText.from_pretrained(
    MODEL_ID, dtype=load_dtype, device_map="auto", low_cpu_mem_usage=True
)
print(f"Loaded {MODEL_ID} ({type(model).__name__}) dtype={load_dtype}", flush=True)

model, hist_s1, train_s1, steps_s1 = run_lora_sft(
    model, processor, train_samples, MAX_OPT_STEPS, LEARNING_RATE, LORA_R, LORA_ALPHA, SEED, "stage1-28L"
)
size_s1 = model_size_stats(model, "V35_STAGE1_MERGED_28L")

MERGED_DIR = Path("/content/v35-merged-full")
if MERGED_DIR.exists():
    shutil.rmtree(MERGED_DIR)
MERGED_DIR.mkdir(parents=True, exist_ok=True)
model.save_pretrained(MERGED_DIR)
processor.save_pretrained(MERGED_DIR)
size_s1["disk_mb"] = round(sum(f.stat().st_size for f in MERGED_DIR.rglob("*") if f.is_file()) / 1e6, 1)
print(f"Saved merged checkpoint to {MERGED_DIR} ({size_s1['disk_mb']} MB on disk)", flush=True)

rep_s1, preds_s1 = evaluate_all(model, processor, "V35_STAGE1_MERGED_28L", ss_data, ground_test, ax_test, glider_test)
'''

CELL_6 = r'''# Cell 6: Direct Weight Pruning Stage A — Lossless Closure-Complete BPE Vocab Pruning
from transformers import AutoProcessor

def _collect_train_text_strings():
    """Strictly train-only calibration texts INCLUDING full render_chat() template tokens."""
    texts = []
    for r in train_samples:
        for m in r["messages"]:
            c = m.get("content", "")
            if isinstance(c, str):
                texts.append(c)
            elif isinstance(c, list):
                for part in c:
                    if part.get("type") == "text":
                        texts.append(part.get("text", ""))
        texts.append(str(r.get("answer", "")))
        texts.append(render_chat(processor, r["messages"], add_generation_prompt=True))
        full_msgs = r["messages"] + [{"role": "assistant", "content": r["answer"]}]
        texts.append(render_chat(processor, full_msgs, add_generation_prompt=False))
    return texts

all_texts = _collect_train_text_strings()
extra_keep_ids = set()
for t in all_texts:
    extra_keep_ids.update(processor.tokenizer.encode(t, add_special_tokens=True))
print(f"Train-only calibration texts={len(all_texts)}, unique observed token IDs={len(extra_keep_ids)}", flush=True)

# Capture original logits on a train-only text prompt BEFORE weight slicing
probe_sample = next(r for r in train_samples if not r.get("has_image"))
probe_text = render_chat(processor, probe_sample["messages"], add_generation_prompt=True)
probe_in = processor(text=[probe_text], return_tensors="pt")
probe_in_dev = {k: v.to(model.device) if hasattr(v, "to") else v for k, v in probe_in.items()}
model.eval()
with torch.no_grad():
    orig_logits = model(**probe_in_dev).logits[:, -1, :].detach().clone()

VP_DIR = Path("/content/v35-vocab-pruned")
if VP_DIR.exists():
    shutil.rmtree(VP_DIR)
# Copy full processor/config assets first, then overwrite pruned tokenizer/config JSONs.
shutil.copytree(MERGED_DIR, VP_DIR, ignore=shutil.ignore_patterns("*.safetensors", "model*.bin", "model.safetensors.index.json"))

keep_old_ids, old_to_new, vp_stats = prune_bpe_tokenizer_files(
    MERGED_DIR, VP_DIR, extra_keep_ids=extra_keep_ids, align_multiple=128, max_bpe_rank=32000, keep_all_cjk=True
)
# CRITICAL: delete stale vocab.json / merges.txt so AutoProcessor loads pruned tokenizer.json!
for stale in ("vocab.json", "merges.txt"):
    sp = VP_DIR / stale
    if sp.exists():
        sp.unlink()
        print(f"Removed stale {sp.name}", flush=True)

emb_stats = prune_vlm_embeddings(model, keep_old_ids, old_to_new)
print("Vocab prune stats:", json.dumps(vp_stats, ensure_ascii=False))
print("Embedding slice stats:", json.dumps(emb_stats, ensure_ascii=False))

if emb_stats["tied"]:
    assert model.get_input_embeddings().weight.data_ptr() == model.get_output_embeddings().weight.data_ptr(), "Tied weights broke!"

processor_vp = AutoProcessor.from_pretrained(str(VP_DIR), trust_remote_code=False)
if hasattr(processor_vp, "image_processor"):
    if hasattr(processor_vp.image_processor, "min_pixels"):
        processor_vp.image_processor.min_pixels = 65536
    if hasattr(processor_vp.image_processor, "max_pixels"):
        processor_vp.image_processor.max_pixels = TRAIN_MAX_PIXELS
if processor_vp.tokenizer.pad_token_id is None:
    processor_vp.tokenizer.pad_token_id = processor_vp.tokenizer.eos_token_id

# Round-trip tokenization verification on 10 ZH/EN/coord/vision-tag strings
rt_strings = [
    "Point to the Minimize button.\nReply ONLY with normalized [y, x] coordinates in 0..1000 (y first, x second).",
    "[90, 645]",
    "click 搜索歌曲 | click 播放",
    "导出我收藏的文档并分享",
    'A AXButton "收起歌词"\nB AXSearchField "搜索歌曲"',
    "none",
    "click, press, type, scroll, open, answer, decline, ask",
    "yes",
    "no",
    "<|im_start|>user\n你好世界<|im_end|>\n<|im_start|>assistant\n",
]
for s in rt_strings:
    old_ids = processor.tokenizer.encode(s, add_special_tokens=False)
    new_ids = processor_vp.tokenizer.encode(s, add_special_tokens=False)
    assert processor_vp.tokenizer.decode(new_ids) == processor.tokenizer.decode(old_ids), f"Round-trip mismatch on {s!r}"
    if all(i in old_to_new for i in old_ids):
        assert new_ids == [old_to_new[i] for i in old_ids], f"ID remap mismatch on {s!r}"
print(f"Round-trip tokenization verified on {len(rt_strings)} ZH/EN/coord/special strings.", flush=True)

# Logit equivalence check: exact remapped IDs first, then full re-tokenized prompt
o_ids = probe_in["input_ids"][0].tolist()
assert all(i in old_to_new for i in o_ids), f"Probe IDs missing: {[i for i in o_ids if i not in old_to_new]}"
remapped = [old_to_new[i] for i in o_ids]
t_remap = torch.tensor([remapped], device=model.device)
with torch.no_grad():
    exact_logits = model(input_ids=t_remap, attention_mask=torch.ones_like(t_remap)).logits[:, -1, :].detach()
exact_diff = verify_vocab_prune_logits(orig_logits, exact_logits, keep_old_ids, atol=5e-2)
print(f"Exact remapped-ID logit equivalence verified! exact_diff={exact_diff:.6f}", flush=True)

probe_vp = processor_vp(text=[probe_text], return_tensors="pt")
n_ids = probe_vp["input_ids"][0].tolist()
sub_diffs = [(k, remapped[k], n_ids[k]) for k in range(min(len(remapped), len(n_ids))) if remapped[k] != n_ids[k]]
probe_vp_dev = {k: v.to(model.device) if hasattr(v, "to") else v for k, v in probe_vp.items()}
with torch.no_grad():
    pruned_logits = model(**probe_vp_dev).logits[:, -1, :].detach()
if len(remapped) == len(n_ids) and not sub_diffs:
    max_diff = verify_vocab_prune_logits(orig_logits, pruned_logits, keep_old_ids, atol=5e-2)
    print(f"Logit equivalence verified! max_abs_diff={max_diff:.6f}", flush=True)
else:
    idx_t = torch.tensor(keep_old_ids, dtype=torch.long, device=orig_logits.device)
    retok_diff = float((orig_logits[..., idx_t].float() - pruned_logits.float().to(orig_logits.device)).abs().max().item())
    print(f"NOTE: BPE subword split diff len {len(remapped)}->{len(n_ids)} diffs={sub_diffs[:6]} retok_diff={retok_diff:.5f}; exact_diff={exact_diff:.6f}", flush=True)
    max_diff = exact_diff
del orig_logits, exact_logits, pruned_logits

model.save_pretrained(VP_DIR)
size_s2 = model_size_stats(model, "V35_STAGE2_VOCAB_PRUNED_28L")
size_s2["disk_mb"] = round(sum(f.stat().st_size for f in VP_DIR.rglob("*") if f.is_file()) / 1e6, 1)
print(f"Saved vocab-pruned checkpoint to {VP_DIR} ({size_s2['disk_mb']} MB on disk)", flush=True)

rep_s2, preds_s2 = evaluate_all(model, processor_vp, "V35_STAGE2_VOCAB_PRUNED_28L", ss_data, ground_test, ax_test, glider_test)
'''

CELL_7 = r'''# Cell 7: Direct Weight Pruning Stage B — BI Layer Pruning (28L -> 24L) + Recovery SFT + Pareto Champion
from zipfile import ZipFile, ZIP_DEFLATED

# Build 64 mixed calibration batches (32 image + 32 text)
calib_img = [s for s in train_samples if s.get("has_image")][:32]
calib_txt = [s for s in train_samples if not s.get("has_image")][:32]
calib_batches = []
for s in calib_img + calib_txt:
    prompt_t = render_chat(processor_vp, s["messages"], add_generation_prompt=True)
    if s.get("has_image"):
        inp = processor_vp(text=[prompt_t], images=[s["image"]], return_tensors="pt")
    else:
        inp = processor_vp(text=[prompt_t], return_tensors="pt")
    calib_batches.append(inp)

bi_scores = compute_layer_bi_scores(model, calib_batches)
print("Block-Influence scores (sorted lowest=most redundant -> highest):")
for li, sc in bi_scores:
    print(f"  layer {li:02d}: BI={sc:.4f}")

_, all_layers, _ = _locate_decoder_layers(model)
n_layers_orig = len(all_layers)
drop_candidates = [li for li, _ in bi_scores if 1 <= li <= n_layers_orig - 2]
drop_indices = sorted(drop_candidates[:DROP_N_LAYERS])
print(f"Dropping {len(drop_indices)} lowest-BI interior layers: {drop_indices}", flush=True)

layer_prune_info = prune_decoder_layers(model, drop_indices)
print("Layer prune info:", json.dumps(layer_prune_info, ensure_ascii=False), flush=True)

# Recovery LoRA SFT (140 steps) to restore hidden-state alignment after layer removal
model, hist_rec, train_rec_s, steps_rec = run_lora_sft(
    model, processor_vp, train_samples, RECOVERY_STEPS, RECOVERY_LR, LORA_R, LORA_ALPHA, SEED + 7, "recovery-24L"
)
size_s3 = model_size_stats(model, f"V35_STAGE3_VOCAB_LAYER_PRUNED_{layer_prune_info['new_layers']}L")

LP_DIR = Path("/content/v35-vocab-layer-pruned")
if LP_DIR.exists():
    shutil.rmtree(LP_DIR)
shutil.copytree(VP_DIR, LP_DIR, ignore=shutil.ignore_patterns("*.safetensors", "model*.bin", "model.safetensors.index.json"))
model.save_pretrained(LP_DIR)
# Keep pruned config updated for new layer count!
cfg_p = LP_DIR / "config.json"
if cfg_p.exists():
    cfg_d = json.loads(cfg_p.read_text(encoding="utf-8"))
    tc_d = cfg_d.get("text_config")
    if isinstance(tc_d, dict):
        tc_d["num_hidden_layers"] = layer_prune_info["new_layers"]
        if isinstance(tc_d.get("layer_types"), list) and len(tc_d["layer_types"]) == n_layers_orig:
            tc_d["layer_types"] = [tc_d["layer_types"][i] for i in layer_prune_info["kept_indices"]]
    elif "num_hidden_layers" in cfg_d:
        cfg_d["num_hidden_layers"] = layer_prune_info["new_layers"]
    cfg_p.write_text(json.dumps(cfg_d, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
size_s3["disk_mb"] = round(sum(f.stat().st_size for f in LP_DIR.rglob("*") if f.is_file()) / 1e6, 1)

rep_s3, preds_s3 = evaluate_all(model, processor_vp, f"V35_STAGE3_LAYER_PRUNED_{layer_prune_info['new_layers']}L", ss_data, ground_test, ax_test, glider_test)

def _mean_acc(rep):
    vals = [
        rep["screenspot_macos"]["acc"],
        rep["screenspot_windows"]["acc"],
        rep["s2ax_ground"]["acc"],
        rep["s2ax_ax_decide"]["acc"],
        rep["glider_bilingual"]["decide"]["acc"],
        rep["glider_bilingual"]["route"]["acc"],
        rep["glider_bilingual"]["decompose"]["acc"],
        rep["glider_bilingual"]["verify"]["acc"],
    ]
    return sum(vals) / len(vals)

m1, m2, m3 = _mean_acc(rep_s1), _mean_acc(rep_s2), _mean_acc(rep_s3)
fp3 = rep_s3["s2ax_ax_decide"]["false_positive"]
champion = (
    f"V35_{layer_prune_info['new_layers']}L_VOCAB_LAYER_PRUNED"
    if (m3 >= m2 - 0.020 and fp3 <= 2)
    else "V35_28L_VOCAB_PRUNED"
)

def _fmt(entry):
    return f"{entry['hit']}/{entry['n']} ({entry['acc']*100:.1f}%)"

print("\n================ V3.5 3-STAGE SUMMARY ================")
print(f"Merged-28L:        params={size_s1['total_params']:,} vocab={size_s1['vocab_size']} est_int4={size_s1['est_int4_mb']}MB mean={m1*100:.2f}%")
print(f"VocabPruned-28L:   params={size_s2['total_params']:,} vocab={size_s2['vocab_size']} est_int4={size_s2['est_int4_mb']}MB mean={m2*100:.2f}%")
print(f"Vocab+Layer-{layer_prune_info['new_layers']}L:   params={size_s3['total_params']:,} vocab={size_s3['vocab_size']} est_int4={size_s3['est_int4_mb']}MB mean={m3*100:.2f}%")
print(f"CHAMPION = {champion}")
rows = [
    ("ScreenSpot-v2 macOS", lambda r: r["screenspot_macos"]),
    ("ScreenSpot-v2 Windows", lambda r: r["screenspot_windows"]),
    ("Screen2AX-Task held-out", lambda r: r["s2ax_ground"]),
    ("Screen2AX-Tree AX decide", lambda r: r["s2ax_ax_decide"]),
    ("Glider ZH/EN decide", lambda r: r["glider_bilingual"]["decide"]),
    ("Glider ZH/EN route", lambda r: r["glider_bilingual"]["route"]),
    ("Glider ZH/EN decompose", lambda r: r["glider_bilingual"]["decompose"]),
    ("Glider ZH/EN verify", lambda r: r["glider_bilingual"]["verify"]),
]
print(f"{'Metric':<26} {'Merged-28L':<17} {'VocabPruned-28L':<17} {'LayerPruned-24L':<17} {'p50(s2/s3)'}")
for name, fn in rows:
    a, b, c = fn(rep_s1), fn(rep_s2), fn(rep_s3)
    print(f"{name:<26} {_fmt(a):<17} {_fmt(b):<17} {_fmt(c):<17} {b['p50_ms']}/{c['p50_ms']}ms")

print(f"macOS icon: {rep_s1['screenspot_macos']['icon_hit']}/63 -> {rep_s2['screenspot_macos']['icon_hit']}/63 -> {rep_s3['screenspot_macos']['icon_hit']}/63")
print(f"macOS text: {rep_s1['screenspot_macos']['text_hit']}/84 -> {rep_s2['screenspot_macos']['text_hit']}/84 -> {rep_s3['screenspot_macos']['text_hit']}/84")
print(f"AX fp:      {rep_s1['s2ax_ax_decide']['false_positive']} -> {rep_s2['s2ax_ax_decide']['false_positive']} -> {rep_s3['s2ax_ax_decide']['false_positive']}")

out_dir = Path("/content/out-v35")
out_dir.mkdir(parents=True, exist_ok=True)
summary = {
    "schema_version": 35,
    "run_tag": RUN_TAG,
    "model_id": MODEL_ID,
    "gpu": gpu_name,
    "vram_gb": round(vram_gb, 1),
    "champion": champion,
    "vocab_prune_stats": vp_stats,
    "emb_stats": emb_stats,
    "logit_max_diff": round(max_diff, 6),
    "bi_scores": [[int(i), round(sc, 5)] for i, sc in bi_scores],
    "layer_prune_info": layer_prune_info,
    "sizes": {"stage1": size_s1, "stage2": size_s2, "stage3": size_s3},
    "mean_acc": {"stage1": round(m1, 4), "stage2": round(m2, 4), "stage3": round(m3, 4)},
    "train_history": {"stage1": hist_s1, "recovery": hist_rec},
    "train_seconds": {"stage1": train_s1, "recovery": train_rec_s},
    "reports": {"stage1": rep_s1, "stage2": rep_s2, "stage3": rep_s3},
}
(out_dir / "v35_report.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
for fname, plist in [("preds_s1.jsonl", preds_s1), ("preds_s2.jsonl", preds_s2), ("preds_s3.jsonl", preds_s3)]:
    with (out_dir / fname).open("w", encoding="utf-8") as f:
        for p in plist:
            f.write(json.dumps(p, ensure_ascii=False) + "\n")
champ_src = LP_DIR if champion.startswith(f"V35_{layer_prune_info['new_layers']}L") else VP_DIR
tok_out = out_dir / "champion_tokenizer"
if tok_out.exists():
    shutil.rmtree(tok_out)
tok_out.mkdir(parents=True, exist_ok=True)
for fn in ("tokenizer.json", "tokenizer_config.json", "config.json", "generation_config.json", "special_tokens_map.json", "chat_template.jinja"):
    fp = champ_src / fn
    if fp.exists():
        shutil.copy2(fp, tok_out / fn)

zip_path = Path("/content/glider-v35-results.zip")
with ZipFile(zip_path, "w", compression=ZIP_DEFLATED) as zf:
    for file in sorted(out_dir.rglob("*")):
        if file.is_file():
            zf.write(file, file.relative_to(out_dir))
print(f"V35_FINISHED {zip_path} {zip_path.stat().st_size} CHAMPION={champion}", flush=True)
'''


def main() -> None:
    cells = [
        v3.md_cell(
            "# Glider Expert V3.5 · Weight-Slimmed Champion (`GUI-Owl-1.5-2B-Instruct`)\n\n"
            "- Stage 1: `r=32, alpha=64` 400-step LoRA SFT + `merge_and_unload()` (28L, full 151,936 vocab)\n"
            "- Stage 2: **无损闭包完备 BPE 词表裁剪** (`glider_weight_slim.py`, 保留 256 byte fallback + ASCII/CJK/UI/特殊视觉 token + 递归 merge 闭包 + 128 对齐) + logit 等价断言\n"
            "- Stage 3: **Block-Influence 结构化层剪枝 (`28L -> 24L`)** + 140-step 恢复 SFT\n"
            "- 自动按 8 项同卷评测选出 Pareto 冠军（若 24L 均值掉点 <= 2.0% 且 `AX fp <= 2` 则选 24L，否则选无损词表裁剪 28L）。\n"
        ),
        v3.code_cell(CELL_1),
        v3.code_cell(v3.CELL_PROTOCOL),
        v3.code_cell(CELL_3),
        v3.code_cell(CELL_4),
        v3.code_cell(v3.CELL_EVAL + "\nprint('CELL_EVAL ready.')\n"),
        v3.code_cell(CELL_5),
        v3.code_cell(CELL_6),
        v3.code_cell(CELL_7),
    ]
    nb = {
        "cells": cells,
        "metadata": {
            "accelerator": "GPU",
            "colab": {"name": "GliderExpertV35_SlimChampion.ipynb"},
            "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
            "language_info": {"name": "python", "version": "3.12"},
        },
        "nbformat": 4,
        "nbformat_minor": 5,
    }
    out = OUT_DIR / "GliderExpertV35_SlimChampion.ipynb"
    out.write_text(json.dumps(nb, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"Wrote {out} ({out.stat().st_size} bytes, {len(cells)} cells)")


if __name__ == "__main__":
    main()
