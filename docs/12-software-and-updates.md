---
title: Software Stack & Updates
section: Manage & Reference
description: Reference for what ships inside the intel-oneapi sysext versus containers, updating and rolling back with bootc and updatectl, firmware updates, and offline image transfers.
order: 40
runme:
  version: v3
skipPrompts: true
---

# Software Stack & Updates

[Project Bluefin](https://docs.projectbluefin.io/) updates the base OS, the Intel oneAPI sysext, desktop apps, and containers independently so you can upgrade or roll back any layer without breaking the others.

## What Ships in the Sysext

| Component | Version | Upstream Project |
| --- | --- | --- |
| **oneAPI Level Zero** | `v1.34.0` | [`oneapi-src/level-zero`](https://github.com/oneapi-src/level-zero) |
| **Intel NPU Driver + Compiler** | `v1.39.1` | [`intel/linux-npu-driver`](https://github.com/intel/linux-npu-driver) |
| **oneTBB** | bundled | [`uxlfoundation/oneTBB`](https://github.com/uxlfoundation/oneTBB) |
| **OpenVINO Runtime** | `2026.5.1` | [`openvinotoolkit/openvino`](https://github.com/openvinotoolkit/openvino) |
| **Utilities & Templates** | `VERSION` | `intel-oneapi-status`, `openvino-model-server.container`, `intel-oneapi.Brewfile`, offline docs |

Everything else — the unified [Intel oneAPI 2026 Toolkit](https://www.intel.com/content/www/us/en/developer/articles/release-notes/intel-oneapi-toolkit-release-notes.html), OpenVINO Dev/NNCF/OVMS, PyTorch XPU, VTune, Advisor, `dpct`, and Intel MPI — runs cleanly in official rootless Podman containers.

## Everyday Update Commands

| Layer | Update Command | Rollback |
| --- | --- | --- |
| **Host OS & kernel drivers** ([`bootc`](https://bootc-dev.github.io/bootc/)) | `sudo bootc upgrade` | `sudo bootc rollback` |
| **Intel oneAPI sysext** ([releases](https://github.com/castrojo/dakota-intel-oneapi/releases)) | `sudo updatectl update component:intel-oneapi` | Remove newer `.raw` in `/var/lib/extensions/intel-oneapi.raw.v/` and refresh |
| **CLI tools (`llmman`, `runme`)** | `brew upgrade` | `brew list --versions` |
| **Desktop GUI apps** | **Bazaar** / `flatpak update` | Flatpak commit rollback |
| **System & Intel ME firmware** | `fwupdmgr refresh && fwupdmgr update` | — |

`just install` enables automatic signed update checks via `systemd-sysupdate-update.timer` (`just uninstall` disables it when no other sysupdate components remain). Check timer status or trigger an immediate check:

```bash {"name":"updates-enable-timer","tag":"updates","excludeFromRunAll":"true","interactive":"false"}
systemctl status systemd-sysupdate-update.timer
updatectl list
```

`InstancesMax=2` keeps your previous signed `.raw` image in `/var/lib/extensions/intel-oneapi.raw.v/`. To roll back after removing the newer `.raw` file, run:

```bash {"name":"updates-sysext-refresh","tag":"updates","excludeFromRunAll":"true","interactive":"false"}
sudo systemd-sysext --image-policy=root=signed refresh
```

## Offline Container Transfers

For air-gapped workstations, save a container directly to a tarball on a connected machine and load it on the target host:

```bash {"name":"updates-offline-tar","tag":"updates","excludeFromRunAll":"true","interactive":"false"}
skopeo copy docker://docker.io/openvino/ubuntu24_runtime:2026.5.1 \
  docker-archive:openvino-runtime-2026.5.1.tar

# On the offline workstation:
podman load -i openvino-runtime-2026.5.1.tar
```
