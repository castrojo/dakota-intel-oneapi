---
title: OpenVINO & Intel NPU
section: AI & OpenVINO
description: Follow the OpenVINO 2026 workflow on Project Bluefin — discover devices, run Python inference, INT4-quantize with NNCF, run GenAI on NPU, and link straight to upstream guides.
order: 11
runme:
  version: v3
skipPrompts: true
---

# OpenVINO & Intel NPU

[**OpenVINO 2026**](https://docs.openvino.ai/2026/index.html) accelerates vision, speech, and generative AI models across Intel CPUs, integrated/discrete GPUs, and NPUs. This page follows the upstream [OpenVINO Workflow](https://docs.openvino.ai/2026/openvino-workflow.html): **check devices → run inference → convert and compress → run GenAI → benchmark**.

For step-by-step hands-on examples beyond this page, browse OpenVINO's [Interactive Python Tutorials](https://docs.openvino.ai/2026/get-started/learn-openvino/interactive-tutorials-python.html) and [`openvino_notebooks`](https://github.com/openvinotoolkit/openvino_notebooks).

## 1. Check Which Devices OpenVINO Sees

Run `hello_query_device` directly on the host:

```bash {"name":"openvino-query-host","tag":"sysext-smoke","interactive":"false"}
hello_query_device
```

On Intel Core Ultra laptops with `/dev/accel/accel*`, you will see both `CPU` and `NPU` (see the [NPU Device Guide](https://docs.openvino.ai/2026/openvino-workflow/running-inference/inference-devices-and-modes/npu-device.html) and [CPU Device Guide](https://docs.openvino.ai/2026/openvino-workflow/running-inference/inference-devices-and-modes/cpu-device.html)).

## 2. Run Your First Python Inference

The `ubuntu24_runtime:2026.5.1` container matches the sysext's OpenVINO version. This quick script builds a small ReLU graph and executes it on OpenVINO:

```bash {"name":"openvino-python-smoke","tag":"intel-smoke","interactive":"false"}
extra_args=()
[ -d /dev/accel ] && extra_args+=(--device /dev/accel --ulimit memlock=-1:-1)
[ -d /dev/dri ] && extra_args+=(--device /dev/dri)
[ "${#extra_args[@]}" -gt 0 ] && extra_args+=(--group-add keep-groups)

podman run --rm -i "${extra_args[@]}" \
  docker.io/openvino/ubuntu24_runtime:2026.5.1 python3 - <<'EOF'
import numpy as np
import openvino as ov
from openvino import opset13

core = ov.Core()
print("OpenVINO:", ov.__version__, "| Devices:", core.available_devices)

x = opset13.parameter([1, 4], np.float32, name="input")
model = ov.Model([opset13.relu(x)], [x], "hello_relu")
compiled = core.compile_model(model, "CPU")
print("Result:", compiled([np.array([[-1.0, 2.0, -3.0, 4.0]], dtype=np.float32)])[0].tolist())
EOF
```

## 3. Convert & Quantize a Hugging Face Model (Optimum Intel + NNCF)

Large models run much faster and use far less memory on an NPU when compressed to **symmetric INT4** (`--sym --group-size 128`) using [Optimum Intel](https://huggingface.co/docs/optimum/intel/index) and [NNCF Weight Compression](https://docs.openvino.ai/2026/openvino-workflow/model-optimization-guide/weight-compression.html) ([`nncf`](https://github.com/openvinotoolkit/nncf)). Use `ubuntu24_dev:2026.5.1` to export a model into `~/.local/share/openvino/models/`:

```bash {"name":"openvino-export-int4","tag":"openvino","excludeFromRunAll":"true","interactive":"false"}
mkdir -p ~/.local/share/openvino/models
podman run --rm -v ~/.local/share/openvino/models:/models \
  docker.io/openvino/ubuntu24_dev:2026.5.1 bash -euo pipefail -c '
    python3 -m pip install --quiet --upgrade "optimum-intel[openvino,nncf]"
    optimum-cli export openvino \
      --model Qwen/Qwen3-0.6B \
      --weight-format int4 \
      --sym \
      --group-size 128 \
      /models/Qwen3-0.6B-int4
  '
```

## 4. Run a GenAI Chat Pipeline on Your NPU

[OpenVINO GenAI](https://docs.openvino.ai/2026/openvino-workflow-generative.html) ([`openvino.genai`](https://github.com/openvinotoolkit/openvino.genai)) manages tokenization and generation loops with minimal dependencies. Pass a persistent `CACHE_DIR` so the NPU compiles the graph only once instead of on every startup (see [Model Caching Overview](https://docs.openvino.ai/2026/openvino-workflow/running-inference/optimize-inference/optimizing-latency/model-caching-overview.html)):

```bash {"name":"openvino-genai-shell","tag":"openvino","excludeFromRunAll":"true","interactive":"true"}
mkdir -p ~/.cache/openvino
podman run --rm -it \
  --device /dev/accel --device /dev/dri --group-add keep-groups --ulimit memlock=-1:-1 \
  -v ~/.local/share/openvino/models:/models:ro \
  -v ~/.cache/openvino:/cache \
  docker.io/openvino/ubuntu24_runtime:2026.5.1 bash
# Inside container:
# python3 -m pip install --quiet openvino-genai
# python3 -c "import openvino_genai as og; pipe = og.LLMPipeline('/models/Qwen3-0.6B-int4', 'NPU', CACHE_DIR='/cache'); print(pipe.generate('Hello from Bluefin!', max_new_tokens=64))"
```

## 5. Benchmark Latency vs. Throughput

Use the host-native [`benchmark_app`](https://docs.openvino.ai/2026/get-started/learn-openvino/openvino-samples/benchmark-tool.html) to compare single-request latency against batch throughput on any OpenVINO IR (`.xml`/`.bin`) or ONNX model:

```bash {"name":"openvino-benchmark","tag":"openvino","excludeFromRunAll":"true","interactive":"false"}
mkdir -p ~/.cache/openvino
benchmark_app -m /path/to/model.xml -d NPU -hint latency -cdir ~/.cache/openvino -t 15
benchmark_app -m /path/to/model.xml -d NPU -hint throughput -cdir ~/.cache/openvino -t 15
```

> **Tip**
>
> The host sysext omits `libopenvino_intel_gpu_plugin.so` until the Intel Compute Runtime (NEO/IGC) is packaged separately. For Intel Arc or integrated GPU inference today, see the [GPU Device Guide](https://docs.openvino.ai/2026/openvino-workflow/running-inference/inference-devices-and-modes/gpu-device.html) and run inside `openvino/ubuntu24_runtime:2026.5.1` or `openvino/model_server:latest-gpu` with `--device /dev/dri --group-add keep-groups`.
