#!/usr/bin/env bash
# Ephemeral dm-verity packaging smoke test (run in CI or container, never localhost).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p \
  "$tmp/stage/usr/bin" \
  "$tmp/stage/usr/lib/x86_64-linux-gnu" \
  "$tmp/stage/usr/lib/udev/rules.d" \
  "$tmp/stage/usr/lib/tmpfiles.d" \
  "$tmp/stage/usr/lib/extension-release.d" \
  "$tmp/stage/usr/share/intel-oneapi/quadlets" \
  "$tmp/stage/usr/share/ublue-os/homebrew/preinstall.d"

for f in benchmark_app hello_query_device; do
  printf '#!/bin/sh\n' > "$tmp/stage/usr/bin/$f"
  chmod 0755 "$tmp/stage/usr/bin/$f"
done

install -Dm755 files/intel-oneapi-status "$tmp/stage/usr/bin/intel-oneapi-status"

for lib in libopenvino.so.2651 libopenvino_intel_npu_compiler.so libze_loader.so.1 libze_intel_npu.so.1 libtbb.so.12; do
  touch "$tmp/stage/usr/lib/x86_64-linux-gnu/$lib"
done

cp files/70-intel-npu.rules "$tmp/stage/usr/lib/udev/rules.d/70-intel-npu.rules"
cp files/intel-oneapi.tmpfiles.conf "$tmp/stage/usr/lib/tmpfiles.d/intel-oneapi.conf"
cp files/99-intel-oneapi-limits.conf "$tmp/stage/usr/share/intel-oneapi/99-intel-oneapi-limits.conf"
install -Dm644 files/openvino-model-server.container "$tmp/stage/usr/share/intel-oneapi/quadlets/openvino-model-server.container"
install -Dm644 files/intel-oneapi.Brewfile "$tmp/stage/usr/share/ublue-os/homebrew/preinstall.d/intel-oneapi.Brewfile"
install -Dm755 scripts/menu-entry.sh "$tmp/stage/usr/libexec/intel-oneapi-menu"
install -Dm755 files/50-intel-oneapi-menu.sh "$tmp/stage/usr/share/ublue-os/user-setup.hooks.d/50-intel-oneapi-menu.sh"
install -Dm644 files/intel-oneapi-menu.service "$tmp/stage/usr/lib/systemd/user/intel-oneapi-menu.service"
mkdir -p "$tmp/stage/usr/lib/systemd/user/graphical-session.target.wants"
ln -sf ../intel-oneapi-menu.service "$tmp/stage/usr/lib/systemd/user/graphical-session.target.wants/intel-oneapi-menu.service"

python3 scripts/build-docs.py --docs-dir docs --version v0.0.0 \
  --output "$tmp/stage/usr/share/doc/intel-oneapi/index.html"
install -d -m 0755 "$tmp/stage/usr/share/doc/intel-oneapi/runbooks"
install -m 0644 docs/*.md "$tmp/stage/usr/share/doc/intel-oneapi/runbooks/"

printf 'ID=_any\nARCHITECTURE=x86-64\nSYSEXT_SCOPE=system\nSYSEXT_ID=intel-oneapi\nSYSEXT_VERSION_ID=0.0.0\nEXTENSION_RELOAD_MANAGER=1\n' \
  > "$tmp/stage/usr/lib/extension-release.d/extension-release.intel-oneapi"

openssl req -x509 -newkey rsa:3072 -sha256 -days 1 -nodes \
  -subj '/CN=Test Verity' -keyout "$tmp/test.key" -out "$tmp/test.crt" 2>/dev/null

ONEAPI_SYSEXT_VERSION=v0.0.0 TARGET_ARCH=x86-64 STAGE_DIR="$tmp/stage" OUT_DIR="$tmp/out" \
  OUT_RAW="$tmp/out/intel-oneapi-0.0.0-x86-64.raw" \
  VERITY_SIGNING_KEY="$tmp/test.key" VERITY_SIGNING_CERT="$tmp/test.crt" \
  ./scripts/pack-sysext.sh

./scripts/verify-sysext.sh "$tmp/out/intel-oneapi-0.0.0-x86-64.raw" "$tmp/test.crt"
