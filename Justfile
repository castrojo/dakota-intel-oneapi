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
    sudo systemctl enable --now systemd-sysupdate-update.timer

    # Apply safe post-merge host refreshes (no background daemons enabled)
    sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/intel-oneapi.conf
    sudo udevadm control --reload-rules
    sudo udevadm trigger --subsystem-match=accel
    sudo ldconfig

    # Integrate Homebrew PATH, llmman + runme (brew-preinstall), and command menu slot 21
    ./scripts/session-integrate.sh install

    echo ""
    echo "Intel oneAPI sysext installed and active (Level Zero, Intel NPU driver, oneTBB, OpenVINO, llmman, runme)."
    echo "Offline docs are available now from 'Intel oneAPI Documentation' in the command menu."
    intel-oneapi-status || true
    echo ""
    echo "Note: Log out and back in once for 'memlock unlimited' (NPU DMA pinning) to take effect."
    echo "Automatic signed updates are enabled via systemd-sysupdate-update.timer."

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
    if ! compgen -G '/etc/sysupdate.*.component' >/dev/null && ! compgen -G '/etc/sysupdate.d/*.transfer' >/dev/null; then
      sudo systemctl disable --now systemd-sysupdate-update.timer 2>/dev/null || true
    fi
    sudo systemd-sysext refresh
    sudo udevadm control --reload-rules
    sudo ldconfig
    # Reconcile menu entry (slot 21) and brew-preinstall after unmerge
    ./scripts/session-integrate.sh uninstall
    echo "Intel oneAPI sysext removed."

# Build the self-contained single-file offline HTML docs into dist/docs/index.html
docs:
    python3 scripts/build-docs.py --docs-dir docs --version "{{version}}" --output dist/docs/index.html

# Validate docs links, Runme cell names/tags, bash syntax, and forbidden terms (safe on localhost)
docs-validate:
    ./scripts/test-docs-runme.sh --mode=validate

# Run no-hardware Runme CI checks (container manifests and Quadlet dry-runs)
test-docs-ci:
    ./scripts/test-docs-runme.sh --mode=ci

# Run Runme Hero Workload smoke tests (default tag: intel-smoke)
test-workloads tag="intel-smoke":
    ./scripts/test-docs-runme.sh --mode=intel --tag="{{tag}}"

# Add "Intel oneAPI Documentation" under "Documentation" in the current user's command menu
menu-install:
    ./scripts/menu-entry.sh install

# Remove "Intel oneAPI Documentation" from the current user's command menu
menu-uninstall:
    ./scripts/menu-entry.sh uninstall

# Static shell & Python validation (safe on localhost)
lint:
    bash -n scripts/*.sh files/intel-oneapi-status files/50-intel-oneapi-menu.sh
    if command -v shellcheck >/dev/null 2>&1; then shellcheck scripts/*.sh files/intel-oneapi-status files/50-intel-oneapi-menu.sh; fi
    python3 -m py_compile scripts/build-docs.py scripts/update-sources.py
    python3 scripts/build-docs.py --docs-dir docs --check
    python3 scripts/update-sources.py --check-pins

# Pack staged rootfs into a signed or unsigned EROFS + dm-verity sysext DDI
package key="" cert="":
    VERITY_SIGNING_KEY="{{key}}" VERITY_SIGNING_CERT="{{cert}}" ./scripts/pack-sysext.sh

# Verify a built .raw sysext image
verify raw cert="":
    ./scripts/verify-sysext.sh "{{raw}}" "{{cert}}"

# Ephemeral dm-verity packaging smoke test (run in CI or cluster, never localhost)
test-repart:
    ./scripts/test-repart.sh
