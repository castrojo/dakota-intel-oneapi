set shell := ["bash", "-euo", "pipefail", "-c"]

version := `tr -d '[:space:]' < VERSION`

default:
    @just --list

# Static shell & Python validation (safe on localhost)
lint:
    bash -n scripts/*.sh
    if command -v shellcheck >/dev/null 2>&1; then shellcheck scripts/*.sh; fi
    python3 -m py_compile scripts/update-sources.py
    python3 scripts/update-sources.py --check-pins

# Submit build, Dakota ABI verification, signing & publish workflow to exo
exo-build ref="main" publish="true":
    argo submit -n argo exo/build-workflow.yaml -p ref="{{ref}}" -p publish-github-release="{{publish}}" --watch

# Pack staged rootfs into a signed or unsigned EROFS + dm-verity sysext DDI
package key="" cert="":
    VERITY_SIGNING_KEY="{{key}}" VERITY_SIGNING_CERT="{{cert}}" ./scripts/pack-sysext.sh

# Verify a built .raw sysext image
verify raw cert="":
    ./scripts/verify-sysext.sh "{{raw}}" "{{cert}}"

# Ephemeral dm-verity packaging smoke test (run in CI or cluster, never localhost)
test-repart:
    #!/usr/bin/env bash
    set -euo pipefail
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    mkdir -p \
      "$tmp/stage/usr/bin" \
      "$tmp/stage/usr/lib/x86_64-linux-gnu" \
      "$tmp/stage/usr/lib/udev/rules.d" \
      "$tmp/stage/usr/lib/tmpfiles.d" \
      "$tmp/stage/usr/lib/extension-release.d" \
      "$tmp/stage/usr/share/intel-oneapi"
    for f in benchmark_app hello_query_device; do
      printf '#!/bin/sh\n' > "$tmp/stage/usr/bin/$f"
      chmod 0755 "$tmp/stage/usr/bin/$f"
    done
    for lib in libopenvino.so.2631 libze_loader.so.1 libze_intel_npu.so.1 libtbb.so.12; do
      touch "$tmp/stage/usr/lib/x86_64-linux-gnu/$lib"
    done
    cp files/70-intel-npu.rules "$tmp/stage/usr/lib/udev/rules.d/70-intel-npu.rules"
    cp files/intel-oneapi.tmpfiles.conf "$tmp/stage/usr/lib/tmpfiles.d/intel-oneapi.conf"
    cp files/99-intel-oneapi-limits.conf "$tmp/stage/usr/share/intel-oneapi/99-intel-oneapi-limits.conf"
    printf 'ID=_any\nARCHITECTURE=x86-64\nSYSEXT_SCOPE=system\nSYSEXT_ID=intel-oneapi\nSYSEXT_VERSION_ID=0.0.0\nIMAGE_ID=intel-oneapi\nIMAGE_VERSION=0.0.0\nEXTENSION_RELOAD_MANAGER=1\n' \
      > "$tmp/stage/usr/lib/extension-release.d/extension-release.intel-oneapi"
    openssl req -x509 -newkey rsa:3072 -sha256 -days 1 -nodes \
      -subj '/CN=Test Verity' -keyout "$tmp/test.key" -out "$tmp/test.crt" 2>/dev/null
    ONEAPI_SYSEXT_VERSION=v0.0.0 TARGET_ARCH=x86-64 STAGE_DIR="$tmp/stage" OUT_DIR="$tmp/out" \
      OUT_RAW="$tmp/out/intel-oneapi-0.0.0-x86-64.raw" \
      VERITY_SIGNING_KEY="$tmp/test.key" VERITY_SIGNING_CERT="$tmp/test.crt" \
      ./scripts/pack-sysext.sh
    ./scripts/verify-sysext.sh "$tmp/out/intel-oneapi-0.0.0-x86-64.raw" "$tmp/test.crt"
