---
title: Serve Models with OVMS
section: AI & OpenVINO
description: Deploy OpenVINO Model Server as a rootless Podman Quadlet for OpenAI-compatible chat/embedding APIs, KServe v2 gRPC/REST, and Prometheus metrics.
order: 12
runme:
  version: v3
skipPrompts: true
---

# Serve Models with OpenVINO Model Server

[**OpenVINO Model Server (OVMS)**](https://docs.openvino.ai/2026/model-server/ovms_what_is_openvino_model_server.html) ([GitHub](https://github.com/openvinotoolkit/model_server)) is a lightweight C++ server that exposes OpenVINO IR, ONNX, and generative AI models over **OpenAI-compatible REST APIs** (`/v3/chat/completions`, `/v3/embeddings`, `/v3/rerank`), **KServe v2 gRPC/REST**, and **Prometheus `/metrics`**.

This sysext includes a ready-to-use rootless [Podman Quadlet](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html) template at `/usr/share/intel-oneapi/quadlets/openvino-model-server.container`. For ready-made model configurations, see the upstream [OVMS LLM Quickstart](https://docs.openvino.ai/2026/model-server/ovms_docs_llm_quickstart.html) and [Continuous Batching Guide](https://docs.openvino.ai/2026/model-server/ovms_demos_continuous_batching.html).

## 1. Set Up the Model Directory & Service

Create a models directory with a starter `config.json`, copy the Quadlet template into your user systemd directory, and start the service:

```bash {"name":"ovms-install-quadlet","tag":"ovms","excludeFromRunAll":"true","interactive":"false"}
mkdir -p ~/.config/containers/systemd ~/.local/share/openvino/models
if [ ! -f ~/.local/share/openvino/models/config.json ]; then
  cat > ~/.local/share/openvino/models/config.json <<'EOF'
{
  "model_config_list": [],
  "monitoring_config": {
    "metrics": {
      "enable": true
    }
  }
}
EOF
fi
cp /usr/share/intel-oneapi/quadlets/openvino-model-server.container ~/.config/containers/systemd/
systemctl --user daemon-reload
systemctl --user enable --now openvino-model-server.service
```

Check the service status with `systemctl --user status openvino-model-server.service`. If you want the server to keep running after you log out, enable linger once: `loginctl enable-linger "$USER"`.

## 2. Enable Intel GPU Acceleration (Optional)

By default the Quadlet runs the CPU image (`docker.io/openvino/model_server:2026.5.1`). On systems with an Intel Arc or integrated GPU, edit `~/.config/containers/systemd/openvino-model-server.container` to use the GPU image and pass `/dev/dri`:

```ini
Image=docker.io/openvino/model_server:latest-gpu
AddDevice=/dev/dri
GroupAdd=keep-groups
```

Then reload and restart:

```bash {"name":"ovms-restart","tag":"ovms","excludeFromRunAll":"true","interactive":"false"}
systemctl --user daemon-reload
systemctl --user restart openvino-model-server.service
```

## 3. Query the OpenAI-Compatible API

Once you add a model to `~/.local/share/openvino/models/config.json`, list loaded models and send a chat completion request:

```bash {"name":"ovms-query-openai","tag":"ovms","excludeFromRunAll":"true","interactive":"false"}
curl -sS http://127.0.0.1:8000/v3/models | python3 -m json.tool
curl -sS http://127.0.0.1:8000/v3/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "Qwen/Qwen3-8B",
    "messages": [{"role": "user", "content": "Explain Level Zero in one sentence."}],
    "max_tokens": 64
  }'
```

Prometheus metrics are exposed at `http://127.0.0.1:8000/metrics`, and gRPC KServe v2 listens on port `9000`.
