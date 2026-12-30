---
title: Local AI & Coding Agents
section: AI & OpenVINO
description: Run local language models, serve an OpenAI-compatible API for coding agents, and add Open WebUI using preinstalled llmman and rootless Podman.
order: 10
runme:
  version: v3
skipPrompts: true
---

# Local AI & Coding Agents

The fastest way to run a local LLM on Project Bluefin is [**`llmman`**](https://github.com/llmmanorg/llmman), which this sysext preinstalls through Homebrew. It handles downloading GGUF models, interactive chat, and exposing an OpenAI-compatible endpoint on `127.0.0.1` for editors and coding agents.

## Check That `llmman` Is Ready

```bash {"name":"llmman-version","tag":"sysext-smoke","interactive":"false"}
llmman --version
```

If it is not installed yet, trigger Homebrew's preinstall service with `systemctl --user start brew-preinstall.service` or install it directly with `brew install llmmanorg/tap/llmman`.

## Download a Model and Chat

Start with a compact quantized model that fits comfortably on a laptop:

```bash {"name":"llmman-chat","tag":"llmman","excludeFromRunAll":"true","interactive":"true"}
llmman pull hf://unsloth/Qwen3-8B-GGUF:Q4_K_M
llmman run Qwen3-8B
```

## Serve a Local API for Coding Agents

Run `llmman` as a local OpenAI-compatible server:

```bash {"name":"llmman-serve","tag":"llmman","excludeFromRunAll":"true","interactive":"false"}
llmman serve --host 127.0.0.1 --port 11434
```

Then point any OpenAI-compatible CLI or editor extension at it (no cloud API key required):

```bash {"name":"llmman-env","tag":"llmman","excludeFromRunAll":"true","interactive":"false"}
export OPENAI_BASE_URL="http://127.0.0.1:11434/v1"
export OPENAI_API_KEY="local"
curl -sS "${OPENAI_BASE_URL}/models"
```

If you prefer serving models with [OpenVINO GenAI](https://docs.openvino.ai/2026/openvino-workflow-generative.html) instead, follow [Serve Models with OVMS](05-model-serving.md) and set `OPENAI_BASE_URL="http://127.0.0.1:8000/v3"`.

## Optional: Add a Browser UI with Open WebUI

Define [Open WebUI](https://docs.openwebui.com/) as a rootless [**Podman Quadlet**](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html) so `systemd --user` manages it automatically:

```bash {"name":"llmman-open-webui","tag":"llmman","excludeFromRunAll":"true","interactive":"false"}
mkdir -p ~/.config/containers/systemd
cat > ~/.config/containers/systemd/open-webui.container <<'EOF'
[Unit]
Description=Open WebUI for Local LLMs
After=network-online.target

[Container]
Image=ghcr.io/open-webui/open-webui:main
PublishPort=3000:8080
Environment=OPENAI_API_BASE_URL=http://host.containers.internal:11434/v1
Environment=WEBUI_AUTH=false
Volume=open-webui:/app/backend/data

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now open-webui.service
```

Open `http://127.0.0.1:3000` in your browser once the image finishes pulling.
