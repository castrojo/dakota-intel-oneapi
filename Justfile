set shell := ["bash", "-euo", "pipefail", "-c"]

version := `tr -d '[:space:]' < VERSION`

default:
    @just --list

# Install and enable the signed Intel oneAPI sysext on Dakota
install:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo install -d /etc/verity.d /etc/sysupdate.intel-oneapi.d /etc/systemd

    # Install dm-verity certificate
    sudo install -m 0644 keys/intel-oneapi-sysext-verity.crt /etc/verity.d/intel-oneapi-sysext-verity.crt

    # Append OpenPGP metadata key idempotently without clobbering existing sysext keys
    if [ -f /etc/systemd/import-pubring.gpg ] && [ ! -f /etc/systemd/import-pubring.pgp ]; then
      KEYRING=/etc/systemd/import-pubring.gpg
    else
      KEYRING=/etc/systemd/import-pubring.pgp
    fi
    FPR="$(gpg --show-keys --with-colons keys/intel-oneapi-sysext-gpg.pgp | awk -F: '/^fpr:/{print $10; exit}')"
    if [ -s "$KEYRING" ] && gpg --show-keys --with-colons "$KEYRING" 2>/dev/null | grep -qxF "fpr:::::::::${FPR}:"; then
      echo "OpenPGP key ${FPR} already present in ${KEYRING}."
    else
      sudo tee -a "$KEYRING" < keys/intel-oneapi-sysext-gpg.pgp >/dev/null
      echo "Added OpenPGP key ${FPR} to ${KEYRING}."
    fi

    # Install systemd-sysupdate component and transfer definitions
    sudo install -m 0644 sysupdate.intel-oneapi.component /etc/sysupdate.intel-oneapi.component
    sudo install -m 0644 sysupdate.intel-oneapi.d/50-intel-oneapi.transfer /etc/sysupdate.intel-oneapi.d/50-intel-oneapi.transfer

    # Download, verify, enable systemd-sysext, and merge
    sudo /usr/lib/systemd/systemd-sysupdate --component=intel-oneapi update
    sudo systemctl enable --now systemd-sysext.service
    sudo systemd-sysext --image-policy=root=signed refresh

    # Apply safe post-merge host refreshes (no background daemons or timers enabled)
    sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/intel-oneapi.conf
    sudo udevadm control --reload-rules
    sudo udevadm trigger --subsystem-match=accel
    sudo ldconfig

    echo ""
    echo "Intel oneAPI sysext installed and active."
    hello_query_device || true
    echo ""
    echo "Note: Log out and back in once for 'memlock unlimited' (NPU DMA pinning) to take effect."
    echo "Optional: enable automatic signed updates with:"
    echo "  sudo systemctl enable --now systemd-sysupdate-update.timer"

# Remove the Intel oneAPI sysext from Dakota
uninstall:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo systemd-sysext unmerge
    sudo rm -rf \
      /var/lib/extensions/intel-oneapi.raw.v \
      /etc/sysupdate.intel-oneapi.component \
      /etc/sysupdate.intel-oneapi.d \
      /etc/verity.d/intel-oneapi-sysext-verity.crt \
      /etc/security/limits.d/99-intel-oneapi-limits.conf
    sudo systemd-sysext refresh
    sudo udevadm control --reload-rules
    sudo ldconfig
    echo "Intel oneAPI sysext removed."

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
    for lib in libopenvino.so.2651 libopenvino_intel_npu_compiler.so libze_loader.so.1 libze_intel_npu.so.1 libtbb.so.12; do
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
