---
title: "Automated Verification (Runme & CI)"
section: Manage & Reference
description: Contributor and CI reference for validating documentation links, container manifests, Brewfile contents, and Podman Quadlet syntax using Runme.
order: 43
runme:
  version: v3
skipPrompts: true
---

# Automated Verification (Runme & CI)

All Markdown pages in this guide are executable [**Runme**](https://docs.runme.dev/) notebooks shipped at `/usr/share/doc/intel-oneapi/runbooks/`. CI-only manifest and Quadlet verification cells run automatically in GitHub Actions and stay hidden from this rendered HTML view.

## Running Checks Locally or in CI

From a clone of `dakota-intel-oneapi`:

```bash {"name":"ci-just-helpers","tag":"runme","excludeFromRunAll":"true","interactive":"false"}
just docs-validate      # static checks: links, anchors, bash -n, forbidden terms
just test-docs-ci       # Runme tag=ci checks (container manifests + Quadlets + Brewfile)
just test-workloads     # Runme tag=intel-smoke checks
```

## Verify Upstream Container Manifests (CI)

Checks that every Docker Hub and GHCR image tag referenced in these docs resolves upstream without pulling image layers:

```bash {"name":"ci-verify-manifests","tag":"ci","interactive":"false"}
for img in \
  docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 \
  docker.io/intel/oneapi-runtime:2026.3.0-devel-ubuntu26.04 \
  docker.io/intel/oneapi-basekit:2025.3.2-0-devel-ubuntu24.04 \
  docker.io/intel/deep-learning-essentials:2026.2.0-devel-ubuntu26.04 \
  docker.io/intel/intel-extension-for-pytorch:2.8.10-xpu \
  docker.io/intel/llm-scaler-vllm:1.5 \
  docker.io/intel/intel-optimized-ml:scikit-learn-2024.0.0-xgboost-2.0.2-pip-base \
  docker.io/openvino/ubuntu24_runtime:2026.5.1 \
  docker.io/openvino/ubuntu24_dev:2026.5.1 \
  docker.io/openvino/model_server:2026.5.1 \
  docker.io/openvino/model_server:latest-gpu \
  ghcr.io/open-webui/open-webui:main; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

## Verify Brewfile & Quadlet Templates (CI)

```bash {"name":"ci-verify-brewfile-and-quadlets","tag":"ci","interactive":"false"}
bf=""
for candidate in \
  "${REPO_ROOT:-}/files/intel-oneapi.Brewfile" \
  "files/intel-oneapi.Brewfile" \
  "../files/intel-oneapi.Brewfile" \
  "/usr/share/ublue-os/homebrew/preinstall.d/intel-oneapi.Brewfile"; do
  if [ -n "$candidate" ] && [ -f "$candidate" ]; then
    bf="$candidate"
    break
  fi
done
test -n "$bf" || { echo "ERROR: intel-oneapi.Brewfile not found" >&2; exit 1; }
grep -q 'llmman' "$bf"
grep -q 'runme' "$bf"
echo "Verified Brewfile: $bf"

if [ -x /usr/libexec/podman/quadlet ]; then
  qsrc=""
  for candidate in \
    "${REPO_ROOT:-}/files/openvino-model-server.container" \
    "files/openvino-model-server.container" \
    "../files/openvino-model-server.container" \
    "/usr/share/intel-oneapi/quadlets/openvino-model-server.container"; do
    if [ -n "$candidate" ] && [ -f "$candidate" ]; then
      qsrc="$candidate"
      break
    fi
  done
  test -n "$qsrc" || { echo "ERROR: openvino-model-server.container not found" >&2; exit 1; }
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  cp "$qsrc" "$tmp/openvino-model-server.container"
  cat > "$tmp/open-webui.container" <<'EOF'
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
  XDG_CONFIG_HOME="$tmp" QUADLET_UNIT_DIRS="$tmp" /usr/libexec/podman/quadlet --user --dryrun >/dev/null
  echo "Quadlet dry-runs OK (OVMS + Open WebUI)"
fi
```
