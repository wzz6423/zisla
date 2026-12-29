# Glider 模型训练、剪枝与评测工具箱

本目录统一存放 Glider 本地端侧模型的训练脚本、无损词表/结构化层剪枝工具、Colab Notebook、合并量化脚本、同卷基准测试脚本与实验报告，方便后续继续迭代优化。

## 目录结构

```text
training/
├── README.zh-CN.md                          # 本说明文档
├── glider_weight_slim.py                    # 闭包完备 BPE 词表裁剪 + BI 层剪枝工具（含 --self-test）
├── build_v3_notebooks.py                    # V3 协议/数据集/评测代码生成器（GUI-Owl 2B / Qwen3.5 4B）
├── build_v35_slim_notebook.py               # V3.5 三阶段训练+剪枝 Colab Notebook 生成器
├── merge_and_quantize_mac.sh                # Apple Silicon 本机 PEFT 合并 + MLX 4-bit / GGUF Q4_K_M 导出
├── bench_litert_skyfall.py                  # LiteRT-LM (.litertlm) C ABI 同卷基准评测脚本
├── notebooks/
│   ├── GliderExpert.ipynb                   # V1 归档
│   ├── GliderExpertV2.ipynb                 # V2（SmolVLM2 + GoClick-Base, 715 MB）
│   ├── GliderExpertV3_GUIOwl2B.ipynb        # V3 2B（r=16, T4, 232 steps）
│   ├── GliderExpertV3_Qwen35_4B.ipynb       # V3 4B（待大显存重试）
│   └── GliderExpertV35_SlimChampion.ipynb   # V3.5 三阶段冠军流程（r=32, A100, 400 steps）
└── reports/
    ├── GliderExpertV2.results.zh-CN.md      # V2 验收记录
    └── GliderExpertV3.results.zh-CN.md      # V3 / V3.5 全量消融与线上 Gemma 4 对比报告
```

## 常用命令

1. **验证剪枝工具（纯标准库，无需 PyTorch）**
   ```bash
   python3 training/glider_weight_slim.py --self-test
   ```
2. **重新生成 Notebook 并校验语法**
   ```bash
   python3 training/build_v35_slim_notebook.py
   python3 -c 'import ast, json; nb = json.load(open("training/notebooks/GliderExpertV35_SlimChampion.ipynb")); [ast.parse("".join(c["source"])) for c in nb["cells"] if c["cell_type"]=="code"]; print("AST OK")'
   ```
3. **本机合并 `r=32` PEFT 适配器并导出独立 MLX 4-bit 模型**
   （国内网络可先将与 HF SHA-256 一致的 `iic/GUI-Owl-1.5-2B-Instruct` 下到本地目录并通过 `BASE_MODEL=/path/to/base-hf` 传入。）
   ```bash
   HF_HUB_DISABLE_XET=1 PYTHON_BIN=python uv run --python 3.12 \
     --with torch --with torchvision --with transformers --with peft --with safetensors \
     --with accelerate --with mlx-vlm --with pillow \
     bash training/merge_and_quantize_mac.sh <adapter_dir> <out_mlx_dir>
   ```
4. **用同一套 V3/V3.5 评测集复测任意 `.litertlm` 模型（CoreAI ANE + Metal GPU）**
   ```bash
   HF_HUB_DISABLE_XET=1 uv run --python 3.12 --with datasets --with pillow --with huggingface_hub \
     python training/bench_litert_skyfall.py --smoke
   ```
   去掉 `--smoke` 即可运行完整 8 项基准 + B4 OOD 测试（支持 `--resume` 断点续跑）。

## 后续迭代建议

- 数据与协议定义集中在 `build_v3_notebooks.py`（`CELL_PROTOCOL`、`CELL_DATASET`、`CELL_EVAL`），修改后重跑 `build_v35_slim_notebook.py` 即可同步 Notebook。
- Qwen3-VL 词表裁剪请保持 `keep_all_cjk=True` 与 `keep_leading_space_cjk=True`（详见 `reports/GliderExpertV3.results.zh-CN.md` 中的 `leading_space_cjk` 根因分析）。
- 本机独立部署与线上 `wzz6423/zisla-glider`（HF / 魔搭）镜像替换前，需确保客户端推理后端与模型格式匹配（当前客户端 `GliderCore` 仅支持单一 `.litertlm` CoreAI 文件）。
