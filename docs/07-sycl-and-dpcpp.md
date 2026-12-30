---
title: SYCL & DPC++ Programming
section: Develop with oneAPI
description: Write single-source heterogeneous C++ with SYCL 2020 and icpx, use oneDPL parallel algorithms, and migrate CUDA code with dpct (SYCLomatic).
order: 20
runme:
  version: v3
skipPrompts: true
---

# SYCL & DPC++ Programming

[**SYCL 2020**](https://registry.khronos.org/SYCL/specs/sycl-2020/html/sycl-2020.html) is an open, ISO C++-based standard for heterogeneous computing. Using the [**Intel oneAPI DPC++/C++ Compiler (`icx`/`icpx`)**](https://www.intel.com/content/www/us/en/docs/dpcpp-cpp-compiler/developer-guide-reference/current/overview.html), you write standard C++ once and target CPUs, Intel integrated/discrete GPUs, and other supported accelerators from the same source file.

For the complete upstream walkthrough, start with the [Intel oneAPI Programming Guide](https://www.intel.com/content/www/us/en/docs/oneapi/programming-guide/current/overview.html) and clone examples directly from [`oneAPI-samples`](https://github.com/oneapi-src/oneAPI-samples).

## Core Mental Model

A SYCL program submits parallel work to a **`sycl::queue`**, which picks a device (GPU if available, otherwise CPU). You share data between host and device using either **buffers** (automatic dependency tracking) or **Unified Shared Memory (USM)** (familiar pointer-based allocation).

## Compile and Run Your First SYCL Program

This example compiles and executes a SAXPY kernel inside the unified 2026 oneAPI Toolkit container (which already has `setvars.sh` configured):

```bash {"name":"sycl-saxpy-smoke","tag":"intel-smoke","interactive":"false"}
extra_args=()
[ -d /dev/dri ] && extra_args+=(--device /dev/dri --group-add keep-groups)

podman run --rm "${extra_args[@]}" \
  docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 bash -euo pipefail -c '
    cat > /tmp/saxpy.cpp <<'\''EOF'\''
#include <cmath>
#include <iostream>
#include <vector>
#include <sycl/sycl.hpp>

int main() {
  constexpr size_t n = 1 << 16;
  std::vector<float> x(n, 1.0f), y(n, 2.0f);
  sycl::queue q;
  std::cout << "Running on: "
            << q.get_device().get_info<sycl::info::device::name>() << "\n";
  {
    sycl::buffer<float, 1> bx(x.data(), n), by(y.data(), n);
    q.submit([&](sycl::handler &h) {
      auto ax = bx.get_access<sycl::access::mode::read>(h);
      auto ay = by.get_access<sycl::access::mode::read_write>(h);
      h.parallel_for(n, [=](sycl::id<1> i) { ay[i] = 2.0f * ax[i] + ay[i]; });
    });
  }
  float max_err = 0.0f;
  for (size_t i = 0; i < n; ++i) max_err = std::fmax(max_err, std::fabs(y[i] - 4.0f));
  std::cout << "Max error: " << max_err << "\n";
  return max_err < 1e-5f ? 0 : 1;
}
EOF
    icpx -fsycl -O2 /tmp/saxpy.cpp -o /tmp/saxpy
    /tmp/saxpy
  '
```

## Choose Which Device Runs Your Code

Inspect the devices SYCL detects inside the container with `sycl-ls`, then switch targets at runtime using `ONEAPI_DEVICE_SELECTOR` without recompiling:

```bash {"name":"sycl-list-devices","tag":"sycl","excludeFromRunAll":"true","interactive":"false"}
podman run --rm --device /dev/dri --group-add keep-groups \
  docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 sycl-ls
```

- Force an Intel GPU via Level Zero: `ONEAPI_DEVICE_SELECTOR=level_zero:gpu ./my_app`
- Force the CPU backend: `ONEAPI_DEVICE_SELECTOR=opencl:cpu ./my_app`

When tuning kernels for Intel GPUs, consult the [oneAPI GPU Optimization Guide](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/current/overview.html).

## Parallel STL Algorithms with `oneDPL`

Before writing custom kernels, check whether [**`oneDPL`**](https://www.intel.com/content/www/us/en/docs/onedpl/developer-guide-api-reference/current/overview.html) ([UXL `oneDPL`](https://github.com/uxlfoundation/oneDPL)) already covers what you need. It extends C++17/20 parallel algorithms (`std::sort`, `std::transform`, `std::reduce`) with `oneapi::dpl::execution::dpcpp_default`, letting standard library calls run directly on SYCL devices.

## Migrating Existing CUDA Code (`dpct` / SYCLomatic)

If you have existing CUDA source files, Intel's [**DPC++ Compatibility Tool (`dpct`)**](https://www.intel.com/content/www/us/en/docs/dpcpp-compatibility-tool/developer-guide-reference/current/get-started-guide.html) (open-source upstream: [SYCLomatic](https://github.com/oneapi-src/SYCLomatic)) automates most of the conversion to SYCL. It lives in `docker.io/intel/oneapi-basekit:2025.3.2-0-devel-ubuntu24.04`:

```bash {"name":"sycl-dpct","tag":"sycl","excludeFromRunAll":"true","interactive":"false"}
podman run --rm -v "$PWD":/workspace -w /workspace \
  docker.io/intel/oneapi-basekit:2025.3.2-0-devel-ubuntu24.04 \
  dpct --in-root=/workspace/cuda_src --out-root=/workspace/sycl_out
```

Review the generated `DPCT*` comments in `sycl_out` for any manual adjustments, then compile with `icpx -fsycl` in the 2026 toolkit container.
