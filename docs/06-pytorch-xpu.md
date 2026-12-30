---
title: PyTorch on Intel XPU & vLLM
section: AI & OpenVINO
description: Train and serve deep learning models on Intel Arc/Data Center GPUs and Xeon CPUs using PyTorch XPU, IPEX, oneDNN, oneCCL, and vLLM.
order: 13
runme:
  version: v3
skipPrompts: true
---

# PyTorch on Intel XPU & vLLM

Intel provides optimized container images for training with [**PyTorch on Intel GPUs (`torch.xpu`)**](https://pytorch.org/docs/stable/notes/get_start_xpu.html) and serving large language models with [**Intel LLM Scaler (vLLM)**](https://github.com/intel/llm-scaler), backed by [**`oneDNN`**](https://oneapi-src.github.io/oneDNN/) ([GitHub](https://github.com/uxlfoundation/oneDNN)) and [**`oneCCL`**](https://oneapi-src.github.io/oneCCL/).

## Launch a PyTorch XPU Environment

Include `--device /dev/dri --group-add keep-groups` so the container can access your Intel GPU, and `--ipc=host` for multi-process PyTorch data loaders and `oneCCL` shared memory. See the [Intel Extension for PyTorch (IPEX) documentation](https://intel.github.io/intel-extension-for-pytorch/) for full optimization guides.

```bash {"name":"pytorch-xpu-shell","tag":"pytorch","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device /dev/dri --group-add keep-groups \
  --ipc=host \
  -v "$PWD":/workspace -w /workspace \
  docker.io/intel/intel-extension-for-pytorch:2.8.10-xpu bash
```

Inside the container, confirm PyTorch sees your GPU:

```python
import torch
import intel_extension_for_pytorch as ipex

print("XPU available:", torch.xpu.is_available())
if torch.xpu.is_available():
    print("Device:", torch.xpu.get_device_name(0))
```

## Serve LLMs on Intel GPUs with vLLM

To run an OpenAI-compatible vLLM server on an Intel Arc or Data Center GPU, use Intel's [`llm-scaler-vllm`](https://github.com/intel/llm-scaler) image:

```bash {"name":"pytorch-vllm-serve","tag":"pytorch","excludeFromRunAll":"true","interactive":"false"}
podman run --rm \
  --device /dev/dri --group-add keep-groups \
  --ipc=host \
  -p 8001:8000 \
  -v ~/.cache/huggingface:/root/.cache/huggingface \
  docker.io/intel/llm-scaler-vllm:1.5 \
  python3 -m vllm.entrypoints.openai.api_server \
    --model Qwen/Qwen3-8B \
    --dtype float16 \
    --max-model-len 8192
```

## Building Custom C++/Python DL Extensions

If you are compiling custom extensions against [`oneDNN`](https://oneapi-src.github.io/oneDNN/), [`oneCCL`](https://oneapi-src.github.io/oneCCL/), or `oneMKL` without pulling the full oneAPI Toolkit, use `docker.io/intel/deep-learning-essentials:2026.2.0-devel-ubuntu26.04` as your build image.
