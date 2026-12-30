---
title: Set Up Your Environment
section: Get Started
description: Prepare your Project Bluefin workstation for Intel NPU and GPU containers, verify permissions, and open your first oneAPI 2026 shell.
order: 2
runme:
  version: v3
skipPrompts: true
---

# Set Up Your Environment

In upstream Intel oneAPI guides (see the [Intel oneAPI Programming Guide](https://www.intel.com/content/www/us/en/docs/oneapi/programming-guide/current/overview.html)), "Set Up Your System" covers installing drivers, adding yourself to groups, and sourcing `setvars.sh`. On [Project Bluefin](https://docs.projectbluefin.io/), the sysext handles the host side for you, so setup comes down to verifying permissions and knowing the two Podman flags for Intel hardware.

## 1. Confirm Device Access and Memory Limits

Intel NPUs expose `/dev/accel/accel*` via the [Intel Linux NPU Driver](https://github.com/intel/linux-npu-driver) (`intel_vpu`), and Intel GPUs expose `/dev/dri/renderD*` via the host `xe`/`i915` kernel driver and [Intel Compute Runtime (NEO/IGC)](https://github.com/intel/compute-runtime) in containers. Both are accessible to your desktop session automatically via the sysext's udev rule (`70-intel-npu.rules`).

```bash {"name":"env-check-devices","tag":"sysext-smoke","interactive":"false"}
ls -l /dev/accel/accel* /dev/dri/renderD* 2>/dev/null || true
ulimit -l
```

Why `ulimit -l` matters: the Intel NPU pins model weights into DMA-accessible RAM. Linux defaults to a 64 KB locked-memory limit, which causes model compilation to fail. This sysext raises the limit to `unlimited` for `@render` and `@wheel` users via `/etc/security/limits.d/99-intel-oneapi-limits.conf` (log out and back in once after first install to activate it).

## 2. How to Pass Accelerators into Podman

Project Bluefin runs containers with **rootless Podman** — no privileged daemon and no `sudo` needed. Add only the flags that match the hardware you want the container to see:

| Hardware | Podman flags |
| --- | --- |
| **Intel NPU** | `--device /dev/accel --group-add keep-groups --ulimit memlock=-1:-1` |
| **Intel Arc or integrated GPU** | `--device /dev/dri --group-add keep-groups` |
| **Both NPU and GPU** | `--device /dev/accel --device /dev/dri --group-add keep-groups --ulimit memlock=-1:-1` |
| **CPU only** (AVX-512 / AMX) | *(none required)* |

`--group-add keep-groups` preserves your host `render` and `video` group memberships inside the container so it can open [Level Zero](https://oneapi-src.github.io/level-zero-spec/level-zero/latest/index.html) and DRM device nodes cleanly. For persistent background services, use [Podman Quadlets (`podman-systemd.unit(5)`)](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html).

## 3. Open the Unified Intel oneAPI 2026 Toolkit

Starting with the [2026 release cycle](https://www.intel.com/content/www/us/en/developer/articles/release-notes/intel-oneapi-toolkit-release-notes.html), Intel combined the former Base Toolkit and HPC Toolkit into a single container: `docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04` (see all tags on [Intel's Docker Hub](https://hub.docker.com/u/intel)). It already has `setvars.sh` applied, so `icx`, `icpx`, `ifx`, `sycl-ls`, `mpiicx`, `vtune`, and `gdb-oneapi` work immediately with no extra sourcing.

Launch an interactive shell with your current folder mounted at `/workspace`:

```bash {"name":"env-oneapi-shell","tag":"podman","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device /dev/dri --group-add keep-groups \
  -v "$PWD":/workspace -w /workspace \
  docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 bash
```

> **Note**
>
> A few tools that Intel split out of the 2026 unified container — **Intel Advisor**, **`oneDAL`**, and **`dpct` (SYCLomatic)** — are still readily available in `docker.io/intel/oneapi-basekit:2025.3.2-0-devel-ubuntu24.04`. The individual guides call this out wherever you need it.

## 4. Check Hybrid Coexistence

If you have a laptop with both an Intel Core Ultra NPU and a discrete NVIDIA GPU, `dakota-intel-oneapi` and `dakota-nvidia-dgx` can be installed side by side without conflicts. Each uses its own paths, status command, and desktop menu entry.

Next, pick a workflow: [Local AI & Coding Agents](03-local-ai.md), [OpenVINO & Intel NPU](04-openvino-and-npu.md), or [SYCL & DPC++ Programming](07-sycl-and-dpcpp.md).
