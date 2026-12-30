# dakota-intel-oneapi

Signed `systemd-sysext` (EROFS + `dm-verity` DDI) of **Intel oneAPI** (Level Zero, Intel NPU userspace driver, oneTBB, and OpenVINO CPU/NPU runtime) for [Project Bluefin Dakota](https://github.com/projectbluefin/dakota) (`x86-64`).

Drop it onto an existing Dakota system to get `hello_query_device`, `benchmark_app`, Level Zero, the Intel NPU driver, oneTBB, and OpenVINO without touching `/etc` manually or rebasing your OS image.

## Contents

| Component | Version | Purpose |
|---|---|---|
| oneAPI Level Zero | `v1.34.0` | Loader, validation, and tracing layers (`libze_loader.so.1`) |
| Intel NPU driver + compiler | `v1.39.1` | Userspace Level Zero driver (`libze_intel_npu.so.1`) and prebuilt NPU compiler (`libopenvino_intel_npu_compiler.so`) |
| oneTBB | bundled | Threading runtime backend (`libtbb.so.12`) |
| OpenVINO | `2026.5.1` | CPU & NPU runtime + compiler (`libopenvino.so.2651`), GGUF/ONNX/IR/TF frontends, `hello_query_device`, `benchmark_app` |
| Host integration | — | `/usr/lib/udev/rules.d/70-intel-npu.rules` (`render` + `uaccess`) and `tmpfiles.d` template for `/etc/security/limits.d/99-intel-oneapi-limits.conf` (`memlock unlimited`) |

Repacks official SHA-256-pinned Intel Linux `x86_64` (Ubuntu 26.04) binaries and compiles only the two small C++ sample tools (`hello_query_device`, `benchmark_app`), keeping builds around 2–4 minutes while ABI-verifying every binary and library against `dakota:testing`. No model weights or container quadlets are bundled in the DDI. The GPU plugin is disabled until IGC / NEO compute-runtime are packaged.

## Quick Install

```bash
git clone https://github.com/castrojo/dakota-intel-oneapi.git
cd dakota-intel-oneapi
just install
```

`just install` handles everything automatically:
- Installs `intel-oneapi-sysext-verity.crt` into `/etc/verity.d/` and idempotently appends the OpenPGP key to `/etc/systemd/import-pubring.pgp` (or `.gpg` on `sysext-test` hosts) without clobbering other sysext keys.
- Configures `systemd-sysupdate`, downloads and verifies the signed DDI, enables `systemd-sysext.service`, and merges with `--image-policy=root=signed`.
- Applies `/usr/lib/tmpfiles.d/intel-oneapi.conf` (`memlock unlimited` limit), reloads udev rules + `ldconfig`, and runs `hello_query_device`.

Log out and back in once for `memlock unlimited` (Intel NPU DMA weight pinning) to take effect.

To remove:

```bash
just uninstall
```

## Manual Install (Without Cloning)

`systemd-sysupdate` downloads and verifies `SHA256SUMS.gpg` against `/etc/systemd/import-pubring.pgp` (or `/etc/systemd/import-pubring.gpg` when that already exists on the host — per `sysupdate.d(5)`, creating `.pgp` stops systemd from reading `.gpg`), then stages versioned `.raw` DDIs into `/var/lib/extensions/intel-oneapi.raw.v/` (per `systemd.v(7)`). Installing `intel-oneapi-sysext-verity.crt` into `/etc/verity.d/` enables `dm-verity` signature enforcement (`--image-policy=root=signed`).

```bash
RELEASE_URL="https://github.com/castrojo/dakota-intel-oneapi/releases/latest/download"

sudo install -d /etc/verity.d /etc/sysupdate.intel-oneapi.d /etc/systemd

# Install dm-verity certificate
curl -fsSL "$RELEASE_URL/intel-oneapi-sysext-verity.crt" | sudo tee /etc/verity.d/intel-oneapi-sysext-verity.crt >/dev/null

# Add OpenPGP metadata key WITHOUT clobbering existing sysext keys
# (preserves /etc/systemd/import-pubring.gpg on dakota:sysext-test hosts)
if [ -f /etc/systemd/import-pubring.gpg ] && [ ! -f /etc/systemd/import-pubring.pgp ]; then
  KEYRING=/etc/systemd/import-pubring.gpg
else
  KEYRING=/etc/systemd/import-pubring.pgp
fi
curl -fsSL "$RELEASE_URL/intel-oneapi-sysext-gpg.pgp" | sudo tee -a "$KEYRING" >/dev/null

# Install systemd-sysupdate component and transfer definitions
curl -fsSL "$RELEASE_URL/sysupdate.intel-oneapi.component" | sudo tee /etc/sysupdate.intel-oneapi.component >/dev/null
curl -fsSL "$RELEASE_URL/50-intel-oneapi.transfer" | sudo tee /etc/sysupdate.intel-oneapi.d/50-intel-oneapi.transfer >/dev/null

# Download, enable systemd-sysext, and merge
sudo /usr/lib/systemd/systemd-sysupdate --component=intel-oneapi update
sudo systemctl enable --now systemd-sysext.service
sudo systemd-sysext --image-policy=root=signed refresh
```

Then apply the limits template, reload udev rules, update the linker cache, and verify detected devices:

```bash
sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/intel-oneapi.conf
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=accel
sudo ldconfig
hello_query_device
```

Log out and back in for the `memlock unlimited` PAM limit in `/etc/security/limits.d/99-intel-oneapi-limits.conf` to apply to your session (needed for Intel NPU DMA weight pinning).

## Quick One-Shot Alternative (`importctl pull-raw`)

For a quick one-off pull without configuring `systemd-sysupdate` (you will not get automatic versioned `.raw.v/` updates or rollback):

```bash
sudo importctl pull-raw --class=sysext --verify=no \
  https://github.com/castrojo/dakota-intel-oneapi/releases/latest/download/intel-oneapi-x86-64.raw.zst \
  intel-oneapi
sudo systemctl enable --now systemd-sysext.service
sudo systemd-sysext --image-policy=root=signed refresh
```

*(Install `intel-oneapi-sysext-verity.crt` into `/etc/verity.d/` first if using `--image-policy=root=signed`.)*

## Automatic Updates & Rollback

Enable systemd's built-in update timer to check for and download signed updates automatically (15 min after boot, every 2–6 hours, and Saturdays; `systemd-sysupdate-notify-sysext.socket` refreshes merged sysexts automatically):

```bash
sudo systemctl enable --now systemd-sysupdate-update.timer
```

Check installed versions or trigger an on-demand update with `updatectl` (if `systemd-sysupdated` was already running before install, restart it once so the new component appears in `updatectl list`):

```bash
updatectl list
sudo updatectl update component:intel-oneapi
```

Or run `systemd-sysupdate` directly:

```bash
sudo /usr/lib/systemd/systemd-sysupdate --component=intel-oneapi update
sudo systemd-sysext --image-policy=root=signed refresh
```

`InstancesMax=2` keeps the previous `.raw` DDI inside `/var/lib/extensions/intel-oneapi.raw.v/`. To roll back, delete the newer `.raw` file from that directory and run:

```bash
sudo systemd-sysext --image-policy=root=signed refresh
```

## Uninstall

```bash
sudo systemd-sysext unmerge
sudo rm -rf /var/lib/extensions/intel-oneapi.raw.v \
  /etc/sysupdate.intel-oneapi.component \
  /etc/sysupdate.intel-oneapi.d \
  /etc/verity.d/intel-oneapi-sysext-verity.crt \
  /etc/security/limits.d/99-intel-oneapi-limits.conf
sudo systemd-sysext refresh
sudo ldconfig
```

## Verify Signatures & Provenance

On GitHub Actions releases, `SHA256SUMS` and `.raw.zst` assets are also signed with Cosign keyless and attested with SLSA provenance:

```bash
cosign verify-blob --bundle SHA256SUMS.sigstore.json \
  --certificate-identity-regexp '^https://github\.com/castrojo/dakota-intel-oneapi/\.github/workflows/release\.yml@refs/(tags/v.+|heads/main)$' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  SHA256SUMS
gh attestation verify SHA256SUMS --repo castrojo/dakota-intel-oneapi
```

## Architecture & Compatibility Notes

- **Zero `/usr` collisions with Dakota:**
  - Built with BuildStream 2 against Dakota's exact `freedesktop-sdk` and `gnome-build-meta` junctions and cache keys.
  - Ships no `/etc` files — `99-intel-oneapi-limits.conf` is staged under `/usr/share/intel-oneapi/` and copied into `/etc/security/limits.d/` if missing via `/usr/lib/tmpfiles.d/intel-oneapi.conf` (`C` rule), preserving user edits and requiring no `systemd-confext`.
  - Never creates `/usr/sbin` (Dakota symlinks `/usr/sbin -> bin`).
- **`bootc` overlayfs stacking limit (`bootc-filesystem(7)`):**
  - Linux limits overlayfs stacking depth to `FILESYSTEM_MAX_STACK_DEPTH = 2`. Do not combine `systemd-sysext` with `bootc usr-overlay` at the same time.
- **Compatibility with Dakota's `sysext-test` branch:**
  - Default standalone builds emit `ID=_any` so the image merges cleanly on both stock Dakota (`:stable`/`:testing`, which currently omits `SYSEXT_LEVEL` in `/usr/lib/os-release`) and `dakota:sysext-test` (`SYSEXT_LEVEL=26.08`).
  - Pass `-o sysext_catalog_mode true` to BuildStream to emit strict `ID=bluefin-dakota` + `SYSEXT_LEVEL=26.08` matching `projectbluefin/dakota`'s `include/sysext-release.yml` and `docs/sysext-catalog.md`.
- **Expected `dm-verity` kernel log message:**
  - Per Dakota's `docs/sysext-catalog.md`, mounting a third-party signed sysext logs `device-mapper: reload ioctl ... failed: Required key not available` and `verity: Root hash verification failed (-ENOKEY)`. The kernel declines the key because it only trusts the Secure Boot key; `systemd-sysext` then verifies the signature against `/etc/verity.d/` and mounts the verified image.

## Build & Release

- **Automated daily updates (GitHub Actions):** [`.github/workflows/release.yml`](.github/workflows/release.yml) runs daily at `08:00 UTC` via [`scripts/update-sources.py`](scripts/update-sources.py) (`--follow-dakota --track-oneapi`) to follow `projectbluefin/dakota`'s latest green `testing` junctions **and** upstream OpenVINO, Intel NPU driver, and verified Level Zero releases. When upstream changes, it builds `sysext/intel-oneapi.bst`, verifies ABI against `dakota:testing`, packs & `dm-verity`-signs the DDI, and only **after** verification passes commits the bump, tags the CalVer release, and publishes the signed GitHub Release + GHCR OCI image.
- **Trigger an immediate update:** `gh workflow run release.yml -R castrojo/dakota-intel-oneapi` (pass `-f force_release=true` to rebuild even with no upstream changes).
- **Manual release / tag:** Push a `v*` tag to run the same release pipeline without re-tracking.
- **Exo cluster (fast path):** `just exo-build` submits [`exo/build-workflow.yaml`](exo/build-workflow.yaml) to BuildGrid RE, verifies ABI inside `dakota:testing`, packs & signs the EROFS + dm-verity DDI, pushes `192.168.1.248:5000/dakota-intel-oneapi`, and publishes the GitHub Release.
- **Local static lint only:** `just lint` (never run builds or `test-repart` on a developer workstation).
