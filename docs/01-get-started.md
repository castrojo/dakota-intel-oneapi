---
title: Get Started
section: Get Started
description: Your Project Bluefin portal to Intel oneAPI 2026 and OpenVINO — check your hardware, jump to the best upstream docs up front, and start building.
order: 1
runme:
  version: v3
skipPrompts: true
---

# Get Started with Intel oneAPI on Project Bluefin

This guide is a **Project Bluefin portal** to **Intel oneAPI 2026** and **OpenVINO**. It gives you the Bluefin setup and runnable starting points up front, then links straight into Intel's, OpenVINO's, and the UXL Foundation's official documentation for deep dives, API references, and tutorials.

Instead of installing gigabytes of compilers onto your base OS or sourcing `setvars.sh` in every shell, Project Bluefin splits the stack cleanly in two:

- **Built into your system** (via this signed `systemd-sysext`): the [Intel Linux NPU Driver](https://github.com/intel/linux-npu-driver), [oneAPI Level Zero](https://oneapi-src.github.io/level-zero-spec/level-zero/latest/index.html), [oneTBB](https://github.com/uxlfoundation/oneTBB), and [OpenVINO 2026.5.1](https://docs.openvino.ai/2026/index.html) CPU/NPU runtime — plus `intel-oneapi-status`, `hello_query_device`, `benchmark_app`, and Homebrew-installed [llmman](https://github.com/llmmanorg/llmman) and [runme](https://docs.runme.dev/).
- **On demand in rootless Podman**: the full [Intel oneAPI 2026 Toolkit](https://www.intel.com/content/www/us/en/developer/tools/oneapi/toolkits.html) (`icx`/`icpx`/`ifx`, SYCL, `oneMKL`, `oneDNN`, `oneCCL`, Intel MPI, VTune, GDB), [OpenVINO Dev / NNCF / Model Server](https://docs.openvino.ai/2026/index.html), and [PyTorch XPU / vLLM](https://pytorch.org/docs/stable/notes/get_start_xpu.html).

Your kernel drivers (`intel_vpu` for NPUs, `xe`/`i915` for Intel GPUs) stay in the signed host OS image and update with [`bootc`](https://bootc-dev.github.io/bootc/).

## Official Upstream Portals

Bookmark the primary upstream docs — this portal summarizes the Bluefin-specific pieces and sends you straight here for the complete reference:

- **Intel oneAPI:** [Documentation Hub](https://www.intel.com/content/www/us/en/developer/tools/oneapi/documentation.html) · [2026 Release Notes](https://www.intel.com/content/www/us/en/developer/articles/release-notes/intel-oneapi-toolkit-release-notes.html) · [Programming Guide](https://www.intel.com/content/www/us/en/docs/oneapi/programming-guide/current/overview.html) · [Code Samples (`oneAPI-samples`)](https://github.com/oneapi-src/oneAPI-samples)
- **OpenVINO 2026:** [Documentation Home](https://docs.openvino.ai/2026/index.html) · [OpenVINO Workflow](https://docs.openvino.ai/2026/openvino-workflow.html) · [Interactive Notebooks (`openvino_notebooks`)](https://github.com/openvinotoolkit/openvino_notebooks)
- **Open Standards & Drivers:** [UXL oneAPI Specification](https://oneapi-spec.uxlfoundation.org/) · [Level Zero Specification](https://oneapi-src.github.io/level-zero-spec/level-zero/latest/index.html) · [Intel Linux NPU Driver](https://github.com/intel/linux-npu-driver)
- **Host OS:** [Project Bluefin Documentation](https://docs.projectbluefin.io/)

## Check Your Hardware and Stack

Open a terminal and run `intel-oneapi-status` to see which CPU vector instructions, Intel NPU nodes, GPU render nodes, and libraries are available on this machine:

```bash {"name":"get-started-status","tag":"sysext-smoke","interactive":"false"}
intel-oneapi-status
```

If you see an `NPU` device under `hello_query_device` and `ulimit -l (memlock): unlimited`, your workstation is ready for local Intel NPU inference. If `memlock` is not `unlimited` yet, log out and back in once so the new limit takes effect.

## What Do You Want to Do?

Jump straight to the task you care about:

- **Chat with a local LLM or wire up a coding agent** — start with [Local AI & Coding Agents](03-local-ai.md) using preinstalled `llmman`.
- **Run or quantize models on an Intel NPU or CPU** — follow [OpenVINO & Intel NPU](04-openvino-and-npu.md).
- **Serve an OpenAI-compatible API locally** — deploy [OpenVINO Model Server](05-model-serving.md) as a background user service.
- **Train or serve PyTorch models on an Intel Arc GPU** — see [PyTorch on Intel XPU & vLLM](06-pytorch-xpu.md).
- **Write C++/SYCL GPU code (or migrate from CUDA)** — follow [SYCL & DPC++ Programming](07-sycl-and-dpcpp.md).
- **Speed up math, threading, or scikit-learn/XGBoost** — read [Math, Threading & ML Libraries](08-performance-libraries.md).
- **Compile Fortran, OpenMP offload, or MPI apps** — see [Fortran, OpenMP Offload & MPI](09-hpc-fortran-and-mpi.md).
- **Profile hotspots or debug device kernels** — go to [Profiling & Debugging](10-profiling-and-debugging.md).

New to passing `/dev/accel` or `/dev/dri` into Podman? Read [Set Up Your Environment](02-environment-setup.md) first.
