---
title: Profiling & Debugging
section: Optimize & Debug
description: Find CPU and GPU bottlenecks with Intel VTune Profiler, check Roofline models with Intel Advisor, debug SYCL code with gdb-oneapi, and trace Level Zero calls.
order: 30
runme:
  version: v3
skipPrompts: true
---

# Profiling & Debugging

Once your application compiles and runs correctly, use Intel's analysis and debugging tools inside rootless Podman to find bottlenecks and inspect device kernels — without disabling Secure Boot or installing out-of-tree kernel modules.

## Find Hotspots with Intel VTune Profiler

Pass `--cap-add=PERFMON` to collect hardware sampling data inside the container. See the [Intel VTune Profiler User Guide](https://www.intel.com/content/www/us/en/docs/vtune-profiler/user-guide/current/overview.html) for GPU offload, microarchitecture, and memory-access analyses.

```bash {"name":"debug-vtune-hotspots","tag":"vtune","excludeFromRunAll":"true","interactive":"false"}
podman run --rm \
  --cap-add=PERFMON \
  --device /dev/dri --group-add keep-groups \
  -v "$PWD":/workspace -w /workspace \
  docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 \
  vtune -collect hotspots -result-dir r001_hotspots -- ./my_app
```

If your kernel restricts hardware counters, check `cat /proc/sys/kernel/perf_event_paranoid` or fall back to pure software sampling with `-knob sampling-mode=sw`.

## Check Roofline & Offload Potential with Intel Advisor

[**Intel Advisor**](https://www.intel.com/content/www/us/en/docs/advisor/user-guide/current/overview.html) helps you see whether a loop is compute-bound or memory-bound before rewriting it for a GPU. It is available in `docker.io/intel/oneapi-basekit:2025.3.2-0-devel-ubuntu24.04`:

```bash {"name":"debug-advisor-roofline","tag":"vtune","excludeFromRunAll":"true","interactive":"false"}
podman run --rm -v "$PWD":/workspace -w /workspace \
  docker.io/intel/oneapi-basekit:2025.3.2-0-devel-ubuntu24.04 \
  advisor --collect=roofline --project-dir=./advisor_proj -- ./my_app
```

## Debug Host and SYCL Device Code with `gdb-oneapi`

Pass `--cap-add=SYS_PTRACE` so [`gdb-oneapi`](https://www.intel.com/content/www/us/en/docs/distribution-for-gdb/user-guide/current/overview.html) can attach to processes and step through both CPU and SYCL device kernels:

```bash {"name":"debug-gdb-shell","tag":"vtune","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --cap-add=SYS_PTRACE \
  --device /dev/dri --group-add keep-groups \
  -v "$PWD":/workspace -w /workspace \
  docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 bash
# Inside container:
# icpx -fsycl -g -O0 my_sycl.cpp -o my_sycl
# gdb-oneapi ./my_sycl
```

## Validate Host Level Zero Calls & GPU Tracing

When troubleshooting host-native OpenVINO or NPU issues, enable the [Level Zero](https://oneapi-src.github.io/level-zero-spec/level-zero/latest/index.html) validation layer to catch invalid API parameters immediately:

```bash {"name":"debug-ze-validate","tag":"debug","excludeFromRunAll":"true","interactive":"false"}
ZE_ENABLE_VALIDATION_LAYER=1 hello_query_device
```

Use `ZE_ENABLE_TRACING_LAYER=1` for API call tracing, or `ZE_AFFINITY_MASK=0` to pin execution to a single accelerator. For lower-level GPU kernel tracing and profiling hooks, see [Intel Profiling Tools Interfaces (`pti-gpu`)](https://github.com/intel/pti-gpu) and the [oneAPI GPU Optimization Guide](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/current/overview.html).
