#!/usr/bin/env bash
set -euo pipefail
# Merge the exact rank-32 V3.5 champion PEFT adapter into mPLUG/GUI-Owl-1.5-2B-Instruct
# and quantize to a standalone 4-bit MLX model (Apple Silicon) or optional GGUF Q4_K_M.
#
# Usage:
#   bash training/merge_and_quantize_mac.sh [ADAPTER_DIR] [OUT_MLX_DIR] [WORK_DIR]

ADAPTER_DIR="${1:-}"
OUT_MLX_DIR="${2:-${HOME}/Downloads/glider-v35-champion-mlx-4bit}"
WORK_DIR="${3:-/tmp/v3_merge_work}"
BASE_MODEL="${BASE_MODEL:-mPLUG/GUI-Owl-1.5-2B-Instruct}"
PYTHON_BIN="${PYTHON_BIN:-python3}"

if [[ -z "${ADAPTER_DIR}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [[ -d "${SCRIPT_DIR}/../adapter" ]]; then
    ADAPTER_DIR="${SCRIPT_DIR}/../adapter"
  else
    ADAPTER_DIR="${WORK_DIR}/adapter"
  fi
fi

if [[ ! -f "${ADAPTER_DIR}/adapter_model.safetensors" ]]; then
  echo "ERROR: adapter_model.safetensors not found in ${ADAPTER_DIR}" >&2
  exit 1
fi

export HF_HUB_DISABLE_XET=1
mkdir -p "${WORK_DIR}/hf-bf16"
echo "[1/3] Merging PEFT adapter from ${ADAPTER_DIR} -> ${WORK_DIR}/hf-bf16 ..."
"${PYTHON_BIN}" - "${BASE_MODEL}" "${ADAPTER_DIR}" "${WORK_DIR}/hf-bf16" <<'PY'
import sys, torch
from pathlib import Path
from transformers import AutoModelForImageTextToText, AutoProcessor
from peft import PeftModel

base_id, adapter_dir, out_dir = sys.argv[1], sys.argv[2], Path(sys.argv[3])
out_dir.mkdir(parents=True, exist_ok=True)
proc = AutoProcessor.from_pretrained(base_id, trust_remote_code=False)
base = AutoModelForImageTextToText.from_pretrained(
    base_id, dtype=torch.bfloat16, device_map="cpu", low_cpu_mem_usage=True
)
merged = PeftModel.from_pretrained(base, adapter_dir).merge_and_unload()
merged.save_pretrained(out_dir, safe_serialization=True)
proc.save_pretrained(out_dir)
import json, shutil
base_cfg = Path(base_id) / "config.json"
cfg_path = out_dir / "config.json"
if base_cfg.exists():
    # Preserve pre-transformers-5 schema (rope_theta, rope_scaling, vision_config.model_type="qwen3_vl")
    shutil.copy2(base_cfg, cfg_path)
else:
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    tc = cfg.get("text_config")
    if isinstance(tc, dict) and isinstance(tc.get("rope_parameters"), dict):
        rp = tc["rope_parameters"]
        if tc.get("rope_theta") is None and "rope_theta" in rp:
            tc["rope_theta"] = rp["rope_theta"]
        if tc.get("rope_scaling") is None:
            tc["rope_scaling"] = {k: v for k, v in rp.items() if k != "rope_theta"}
    vc = cfg.get("vision_config")
    if isinstance(vc, dict) and vc.get("model_type") == "qwen3_vl_vision":
        vc["model_type"] = "qwen3_vl"
    cfg_path.write_text(json.dumps(cfg, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("Saved merged BF16 model to", out_dir, flush=True)
PY

echo "[2/3] Converting to standalone MLX 4-bit model -> ${OUT_MLX_DIR} ..."
rm -rf "${OUT_MLX_DIR}"
"${PYTHON_BIN}" -m mlx_vlm.convert \
  --hf-path "${WORK_DIR}/hf-bf16" \
  --mlx-path "${OUT_MLX_DIR}" \
  -q --q-bits 4
echo "Saved standalone MLX 4-bit model to ${OUT_MLX_DIR}"

echo "[3/3] Optional GGUF Q4_K_M export ..."
if command -v llama-quantize >/dev/null 2>&1 && [[ -n "${LLAMA_CPP_DIR:-}" ]] && [[ -f "${LLAMA_CPP_DIR}/convert_hf_to_gguf.py" ]]; then
  "${PYTHON_BIN}" "${LLAMA_CPP_DIR}/convert_hf_to_gguf.py" "${WORK_DIR}/hf-bf16" --outtype f16 --outfile "${WORK_DIR}/glider-v35-f16.gguf"
  llama-quantize "${WORK_DIR}/glider-v35-f16.gguf" "${WORK_DIR}/glider-v35-q4_k_m.gguf" Q4_K_M
  "${PYTHON_BIN}" "${LLAMA_CPP_DIR}/convert_hf_to_gguf.py" "${WORK_DIR}/hf-bf16" --mmproj --outtype f16 --outfile "${WORK_DIR}/glider-v35-mmproj-f16.gguf"
  echo "Saved GGUF Q4_K_M + mmproj to ${WORK_DIR}/"
else
  echo "Skip GGUF (set LLAMA_CPP_DIR=/path/to/llama.cpp to also emit Q4_K_M GGUF + mmproj)"
fi
echo "DONE."
