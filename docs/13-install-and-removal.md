---
title: Installation & Removal
section: Manage & Reference
description: Reference for what just install configures, installing on another Project Bluefin workstation without cloning, and cleanly removing the sysext.
order: 41
runme:
  version: v3
skipPrompts: true
---

# Installation & Removal

> **Info**
>
> If you opened this guide from **Intel oneAPI Documentation** in your desktop menu, the `intel-oneapi` sysext is **already installed and active** on this workstation.

## Quick Install

Clone the repository and run `just install` (see [dakota-intel-oneapi releases](https://github.com/castrojo/dakota-intel-oneapi/releases)):

```bash {"name":"install-quick","tag":"install","excludeFromRunAll":"true","interactive":"false"}
git clone https://github.com/castrojo/dakota-intel-oneapi.git
cd dakota-intel-oneapi
just install
```

This installs the `dm-verity` certificate and OpenPGP key (without clobbering other sysext keys), configures `systemd-sysupdate`, merges the signed DDI, enables `systemd-sysupdate-update.timer` for automatic signed updates, seeds `/etc/security/limits.d/99-intel-oneapi-limits.conf`, reloads udev rules for `/dev/accel`, triggers Homebrew preinstall for `llmman` and `runme`, and adds **Intel oneAPI Documentation** (slot `21`) to the GNOME desktop menu.

Log out and back in once for `memlock unlimited` to take effect.

## Manual Install (Without Cloning)

```bash {"name":"install-manual","tag":"install","excludeFromRunAll":"true","interactive":"false"}
RELEASE_URL="https://github.com/castrojo/dakota-intel-oneapi/releases/latest/download"
sudo install -d /etc/verity.d /etc/sysupdate.intel-oneapi.d /etc/systemd

curl -fsSL "$RELEASE_URL/intel-oneapi-sysext-verity.crt" | sudo tee /etc/verity.d/intel-oneapi-sysext-verity.crt >/dev/null
if [ -f /etc/systemd/import-pubring.gpg ] && [ ! -f /etc/systemd/import-pubring.pgp ]; then
  KEYRING=/etc/systemd/import-pubring.gpg
else
  KEYRING=/etc/systemd/import-pubring.pgp
fi
curl -fsSL "$RELEASE_URL/intel-oneapi-sysext-gpg.pgp" | sudo tee -a "$KEYRING" >/dev/null
curl -fsSL "$RELEASE_URL/sysupdate.intel-oneapi.component" | sudo tee /etc/sysupdate.intel-oneapi.component >/dev/null
curl -fsSL "$RELEASE_URL/50-intel-oneapi.transfer" | sudo tee /etc/sysupdate.intel-oneapi.d/50-intel-oneapi.transfer >/dev/null

sudo /usr/lib/systemd/systemd-sysupdate --component=intel-oneapi update
sudo systemctl enable --now systemd-sysext.service
sudo systemd-sysext --image-policy=root=signed refresh
sudo systemctl enable --now systemd-sysupdate-update.timer
sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/intel-oneapi.conf
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=accel
sudo ldconfig
intel-oneapi-status
```

Open this documentation offline from any terminal with:

```text
xdg-open /usr/share/doc/intel-oneapi/index.html
```

## Uninstall

To remove the sysext, disable `systemd-sysupdate-update.timer` (when no other sysupdate components remain), drop the desktop menu entry, and reconcile Homebrew preinstall (leaving other sysexts like `dakota-nvidia-dgx` untouched):

```bash {"name":"install-uninstall","tag":"install","excludeFromRunAll":"true","interactive":"false"}
cd dakota-intel-oneapi
just uninstall
```
