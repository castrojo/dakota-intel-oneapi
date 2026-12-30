---
title: Performance Tuning
section: Optimize & Debug
description: Practical workstation tuning for Intel NPU DMA memory pinning, Core Ultra P-core/E-core scheduling, compiled model caching, and GNOME power modes.
order: 31
runme:
  version: v3
skipPrompts: true
---

# Performance Tuning

A few small workstation settings make a noticeable difference for local AI and oneAPI throughput on Intel hardware.

## Keep `memlock` Unlimited for Intel NPU

Intel NPU DMA weight pinning requires locked memory beyond Linux's 64 KB default (see the [Intel Linux NPU Driver](https://github.com/intel/linux-npu-driver)). This sysext seeds `/etc/security/limits.d/99-intel-oneapi-limits.conf` so `@render` and `@wheel` users receive `memlock unlimited`.

Confirm it is active in your shell (log out and back in once after first install):

```bash {"name":"tuning-memlock","tag":"sysext-smoke","interactive":"false"}
ulimit -l
```

## Hybrid CPU Scheduling (P-Cores vs. E-Cores)

Intel Core Ultra processors combine Performance (P) and Efficiency (E) cores. OpenVINO uses its bundled **oneTBB** + `hwloc` runtime to schedule threads automatically based on the hint you choose (see the [OpenVINO CPU Device Guide](https://docs.openvino.ai/2026/openvino-workflow/running-inference/inference-devices-and-modes/cpu-device.html)):

- **`-hint latency`** favors P-cores for the fastest single-request response time.
- **`-hint throughput`** saturates both P-cores and E-cores for higher batch throughput.

Inspect your CPU topology and vector instruction flags:

```bash {"name":"tuning-cpu","tag":"sysext-smoke","interactive":"false"}
lscpu | grep -E 'Model name|CPU\(s\):|Thread|Core|Flags' | head -n 10
```

## Cache Compiled NPU Models

First-run graph compilation on an Intel NPU can take several seconds (see the [OpenVINO NPU Device Guide](https://docs.openvino.ai/2026/openvino-workflow/running-inference/inference-devices-and-modes/npu-device.html) and [Model Caching Overview](https://docs.openvino.ai/2026/openvino-workflow/running-inference/optimize-inference/optimizing-latency/model-caching-overview.html)). Always point your apps at a persistent cache directory so subsequent startups are near-instant:

- With `benchmark_app`: pass `-cdir ~/.cache/openvino`.
- In Python/C++ OpenVINO code: set the `CACHE_DIR` property on `ov.Core()` before calling `compile_model()`.

For GPU kernel-level tuning guidance, see the [oneAPI GPU Optimization Guide](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/current/overview.html).

## Power Modes & Kernel Arguments

- Use **GNOME Quick Settings → Power Mode** (`Performance` vs. `Balanced` vs. `Power Saver`) to shift CPU/platform power budgets without editing sysctls.
- **Project Bluefin boots a signed Unified Kernel Image (UKI) via `systemd-boot` and [`bootc`](https://bootc-dev.github.io/bootc/).** If you build a custom image and need persistent kernel arguments, place them in `/usr/lib/bootc/kargs.d/*.toml`.
