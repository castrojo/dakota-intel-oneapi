---
title: Math, Threading & ML Libraries
section: Develop with oneAPI
description: Use Intel's tuned performance libraries — oneMKL, oneTBB, oneDAL (scikit-learn-intelex), and IPP — with direct links to upstream API references.
order: 21
runme:
  version: v3
skipPrompts: true
---

# Math, Threading & ML Libraries

Upstream Intel oneAPI recommends **API-based programming** whenever possible: calling tuned libraries is simpler, more portable, and usually faster than writing hand-optimized kernels. On Intel CPUs these libraries automatically dispatch to AVX2, AVX-512, and AMX instructions, and `oneMKL` can also offload to Intel GPUs.

- **`oneMKL`** — BLAS, LAPACK, sparse solvers, FFTs, and random number generators. Browse the [C Reference](https://www.intel.com/content/www/us/en/docs/onemkl/developer-reference-c/current/overview.html), [SYCL/DPC++ Reference](https://www.intel.com/content/www/us/en/docs/onemkl/developer-reference-dpcpp/current/overview.html), or [UXL `oneMath`](https://github.com/uxlfoundation/oneMath).
- **`oneTBB`** — task-based C++ parallelism and scalable memory allocation (also bundled on the host sysext as `libtbb.so.12` for OpenVINO). See the [oneTBB Developer Guide](https://www.intel.com/content/www/us/en/docs/onetbb/developer-guide-api-reference/current/overview.html) and [UXL `oneTBB`](https://github.com/uxlfoundation/oneTBB).
- **`oneDAL` / `scikit-learn-intelex`** — drop-in acceleration for scikit-learn algorithms and XGBoost. See [scikit-learn-intelex](https://intel.github.io/scikit-learn-intelex/) and [UXL `oneDAL`](https://github.com/uxlfoundation/oneDAL).
- **`IPP` & `IPP Cryptography`** — optimized image processing, signal processing, compression, and crypto primitives (available via `$IPPROOT` and `$IPPCRYPTOROOT` in the 2026 toolkit container). See the [Intel IPP Developer Reference](https://www.intel.com/content/www/us/en/docs/ipp/developer-guide-reference/current/overview.html).

## Compile and Run a `oneMKL` + `oneTBB` Example

Link `oneMKL` with `-qmkl` and `oneTBB` with `-ltbb` inside `intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04`:

```bash {"name":"libs-mkl-tbb-smoke","tag":"intel-smoke","interactive":"false"}
podman run --rm docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 \
  bash -euo pipefail -c '
    cat > /tmp/mkl_tbb.cpp <<'\''EOF'\''
#include <cmath>
#include <iostream>
#include <vector>
#include <mkl.h>
#include <tbb/parallel_for.h>

int main() {
  constexpr int N = 4;
  std::vector<float> A(N * N, 1.0f), B(N * N, 2.0f), C(N * N, 0.0f);
  cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans,
              N, N, N, 1.0f, A.data(), N, B.data(), N, 0.0f, C.data(), N);
  tbb::parallel_for(0, N * N, [&](int i) { C[i] += 1.0f; });
  float sum = 0.0f;
  for (float v : C) sum += v;
  std::cout << "Checksum: " << sum << " (expected 144)\n";
  return std::fabs(sum - 144.0f) < 1e-4f ? 0 : 1;
}
EOF
    icpx -O2 /tmp/mkl_tbb.cpp -qmkl -ltbb -o /tmp/mkl_tbb
    /tmp/mkl_tbb
  '
```

## Accelerate Scikit-Learn & XGBoost with `oneDAL`

For classical machine learning, `patch_sklearn()` replaces scikit-learn estimators with [`oneDAL`](https://github.com/uxlfoundation/oneDAL)-accelerated implementations with no changes to your training code:

```bash {"name":"libs-sklearn-intelex","tag":"onemkl","excludeFromRunAll":"true","interactive":"false"}
podman run --rm \
  docker.io/intel/intel-optimized-ml:scikit-learn-2024.0.0-xgboost-2.0.2-pip-base \
  python3 -c "from sklearnex import patch_sklearn; patch_sklearn(); import xgboost; print('XGBoost:', xgboost.__version__)"
```
