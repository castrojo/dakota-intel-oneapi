# dakota-intel-oneapi

Signed `systemd-sysext` (EROFS + `dm-verity` DDI) of **Intel oneAPI** (Level Zero, Intel NPU userspace driver, oneTBB, and OpenVINO CPU/NPU runtime) for [Project Bluefin Dakota](https://github.com/projectbluefin/dakota) (`x86-64`).

Drop it onto an existing Dakota system to get `hello_query_device`, `benchmark_app`, `intel-oneapi-status`, Level Zero, the Intel NPU driver, oneTBB, OpenVINO, an OpenVINO Model Server Quadlet template, and integrated offline docs covering the entire upstream Intel oneAPI 2026 & OpenVINO ecosystem — without touching `/etc` manually or rebasing your OS image.

## Contents

| Component | Version | Purpose |
|---|---|---|
| oneAPI Level Zero | `v1.34.0` | Loader, validation, and tracing layers (`libze_loader.so.1`) |
| Intel NPU driver + compiler | `v1.39.1` | Userspace Level Zero driver (`libze_intel_npu.so.1`) and prebuilt NPU compiler (`libopenvino_intel_npu_compiler.so`) |
| oneTBB | bundled | Threading runtime backend (`libtbb.so.12`) |
| OpenVINO | `2026.5.1` | CPU & NPU runtime + compiler (`libopenvino.so.2651`), GGUF/ONNX/IR/TF frontends, `hello_query_device`, `benchmark_app` |
| Status CLI & Quadlet | `VERSION` / `2026.5.1` | `intel-oneapi-status` health summary and rootless Podman Quadlet template (`openvino-model-server.container`) |
| Local AI & Runbooks CLI | `brew-preinstall` | `llmman` and `runme` via `/usr/share/ublue-os/homebrew/preinstall.d/intel-oneapi.Brewfile` |
| Offline Docs & Runbooks | `VERSION` | Self-contained searchable web guide (`/usr/share/doc/intel-oneapi/index.html`) and Runme-executable Hero Workloads (`/usr/share/doc/intel-oneapi/runbooks/`) |
| Host integration | — | `/usr/lib/udev/rules.d/70-intel-npu.rules` (`render` + `uaccess`) and `tmpfiles.d` template for `/etc/security/limits.d/99-intel-oneapi-limits.conf` (`memlock unlimited`) |

Repacks official SHA-256-pinned Intel Linux `x86_64` (Ubuntu 26.04) binaries and compiles only the two small C++ sample tools (`hello_query_device`, `benchmark_app`), keeping builds around 2–4 minutes while ABI-verifying every binary and library against `dakota:testing`. Heavy toolkits (unified Intel oneAPI Toolkit `2026.3.0`, `ifx`, SYCL, `oneMKL`, `oneDNN`, `oneCCL`, `oneDAL`, `IPP`, Intel MPI, VTune, Advisor, `gdb-oneapi`, `dpct`, OpenVINO Dev/NNCF/OVMS, PyTorch XPU / IPEX / vLLM) run via verified rootless Podman containers documented in the offline guide.

## Quick Install

```bash
git clone https://github.com/castrojo/dakota-intel-oneapi.git
cd dakota-intel-oneapi
just install
```

`just install` handles everything automatically:
- Installs `intel-oneapi-sysext-verity.crt` into `/etc/verity.d/` and idempotently appends the OpenPGP key to `/etc/systemd/import-pubring.pgp` (or `.gpg` on `sysext-test` hosts) without clobbering other sysext keys.
- Configures `systemd-sysupdate`, downloads and verifies the signed DDI, enables `systemd-sysext.service`, merges with `--image-policy=root=signed`, and enables `systemd-sysupdate-update.timer` for automatic signed updates (`just uninstall` disables it when no other `/etc/sysupdate.*.component` sysexts remain).
- Applies `/usr/lib/tmpfiles.d/intel-oneapi.conf` (`memlock unlimited` limit), reloads udev rules + `ldconfig`.
- Runs `scripts/session-integrate.sh install`: adds Homebrew bin to the live session `PATH`, triggers `brew-preinstall` immediately so `llmman` and `runme` install right away, and adds **Intel oneAPI Documentation** (slot `21`) right under **Documentation** in the GNOME command menu (coexisting cleanly with **NVidia Documentation** at slot `20`).
- Runs `intel-oneapi-status`.

Log out and back in once for `memlock unlimited` (Intel NPU DMA weight pinning) to take effect.

To preview, validate, or test the Runme-backed Hero Workloads docs:

```bash
just docs
just docs-validate
just test-workloads          # runs tag=intel-smoke
```

To remove (and drop the command menu entry):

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
if [ -f /etc/systemd/import-pubring.gpg ] && [ ! -f /etc/systemd/import-pubring.pgp ]; then
  KEYRING=/etc/systemd/import-pubring.gpg
else
  KEYRING=/etc/systemd/import-pubring.pgp
fi
curl -fsSL "$RELEASE_URL/intel-oneapi-sysext-gpg.pgp" | sudo tee -a "$KEYRING" >/dev/null

# Install systemd-sysupdate component and transfer definitions
curl -fsSL "$RELEASE_URL/sysupdate.intel-oneapi.component" | sudo tee /etc/sysupdate.intel-oneapi.component >/dev/null
curl -fsSL "$RELEASE_URL/50-intel-oneapi.transfer" | sudo tee /etc/sysupdate.intel-oneapi.d/50-intel-oneapi.transfer >/dev/null

# Download, enable systemd-sysext, merge, and enable automatic updates
sudo /usr/lib/systemd/systemd-sysupdate --component=intel-oneapi update
sudo systemctl enable --now systemd-sysext.service
sudo systemd-sysext --image-policy=root=signed refresh
sudo systemctl enable --now systemd-sysupdate-update.timer

# Apply limits template, reload udev rules, update linker cache, and verify
sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/intel-oneapi.conf
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=accel
sudo ldconfig
intel-oneapi-status
```

## Automatic Updates & Rollback

`just install` enables `systemd-sysupdate-update.timer` automatically (`just uninstall` turns it off when no other sysupdate components remain). Check timer status, list installed versions, or trigger an immediate update:

```bash
systemctl status systemd-sysupdate-update.timer
updatectl list
sudo updatectl update component:intel-oneapi
```

`InstancesMax=2` keeps the previous `.raw` DDI inside `/var/lib/extensions/intel-oneapi.raw.v/`. To roll back, delete the newer `.raw` file from that directory and run:

```bash
sudo systemd-sysext --image-policy=root=signed refresh
```

## Architecture & Compatibility Notes

- **Zero `/etc`, zero `/usr/sbin`, zero host `IMAGE_ID`/`IMAGE_VERSION`:** follows systemd 262 DDI best practices (`extension-release.intel-oneapi` uses `ID=_any`, `SYSEXT_ID`, `SYSEXT_VERSION_ID`, `SYSEXT_SCOPE=system`).
- **Coexists with `dakota-nvidia-dgx`:** uses separate doc paths, Quadlet paths, Brewfile name, status CLI, and GNOME Custom Command Menu slot `21`.
- **`bootc` overlayfs stacking limit (`bootc-filesystem(7)`):** do not combine `systemd-sysext` with `bootc usr-overlay` at the same time.
- **Expected `dm-verity` kernel log message:** mounting a third-party signed sysext logs `verity: Root hash verification failed (-ENOKEY)`; `systemd-sysext` then verifies the signature against `/etc/verity.d/` and mounts the verified image.

## Build & Release

- **Automated daily updates (GitHub Actions):** [`.github/workflows/release.yml`](.github/workflows/release.yml) runs daily at `08:00 UTC` via [`scripts/update-sources.py`](scripts/update-sources.py) (`--follow-dakota --track-oneapi`) to follow `projectbluefin/dakota`'s latest green `testing` junctions and upstream OpenVINO, Intel NPU driver, and Level Zero releases.
- **Docs drift checks:** [`.github/workflows/docs-drift.yml`](.github/workflows/docs-drift.yml) runs weekly on Mondays at `06:00 UTC` to verify upstream Docker Hub/GHCR container manifests and Podman Quadlet syntax.
- **Local static lint only:** `just lint` (never run builds or `test-repart` on a developer workstation).
