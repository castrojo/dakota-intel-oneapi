---
title: "Fortran, OpenMP Offload & MPI"
section: Develop with oneAPI
description: Compile Fortran and C++ HPC workloads with ifx, OpenMP GPU offload, and Intel MPI using the unified Intel oneAPI 2026 Toolkit.
order: 22
runme:
  version: v3
skipPrompts: true
---

# Fortran, OpenMP Offload & MPI

In **Intel oneAPI 2026**, the former HPC Toolkit is unified into `docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04`. It includes the [**Intel Fortran Compiler (`ifx`)**](https://www.intel.com/content/www/us/en/docs/fortran-compiler/developer-guide-reference/current/overview.html), [**OpenMP target offload**](https://www.intel.com/content/www/us/en/docs/dpcpp-cpp-compiler/developer-guide-reference/current/openmp-offload-support.html), `libfabric` (OFI), and the [**Intel MPI Library**](https://www.intel.com/content/www/us/en/docs/mpi-library/developer-guide-linux/current/overview.html).

Browse runnable HPC samples directly in [`oneAPI-samples`](https://github.com/oneapi-src/oneAPI-samples).

## Compile and Run a 2-Rank Intel MPI Program

```bash {"name":"hpc-mpi-smoke","tag":"intel-smoke","interactive":"false"}
podman run --rm docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 \
  bash -euo pipefail -c '
    cat > /tmp/mpi_hello.c <<'\''EOF'\''
#include <mpi.h>
#include <stdio.h>

int main(int argc, char **argv) {
  MPI_Init(&argc, &argv);
  int rank = 0, size = 0;
  MPI_Comm_rank(MPI_COMM_WORLD, &rank);
  MPI_Comm_size(MPI_COMM_WORLD, &size);
  printf("Hello from MPI rank %d of %d\n", rank, size);
  MPI_Finalize();
  return 0;
}
EOF
    mpiicx -O2 /tmp/mpi_hello.c -o /tmp/mpi_hello
    mpirun -n 2 /tmp/mpi_hello
  '
```

Use `mpiifx` in place of `mpiicx` for Fortran MPI programs.

## OpenMP Target Offload to Intel GPUs

Compile existing C/C++ or Fortran OpenMP loops for Intel GPU offload by adding `-fiopenmp -fopenmp-targets=spir64` (see the [OpenMP Offload Guide](https://www.intel.com/content/www/us/en/docs/dpcpp-cpp-compiler/developer-guide-reference/current/openmp-offload-support.html) and [oneAPI GPU Optimization Guide](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/current/overview.html)):

```bash {"name":"hpc-openmp-offload","tag":"hpc","excludeFromRunAll":"true","interactive":"false"}
podman run --rm --device /dev/dri --group-add keep-groups \
  -v "$PWD":/workspace -w /workspace \
  docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04 \
  icpx -fiopenmp -fopenmp-targets=spir64 -O2 app.cpp -o app
```

For Fortran, use `ifx -fiopenmp -fopenmp-targets=spir64 -O2 app.f90 -o app`.

## Process Pinning & Slim Runtime Containers

- **Pin MPI ranks cleanly:** on hybrid CPUs or multi-socket systems, set `I_MPI_PIN_DOMAIN=omp` or `I_MPI_PIN_PROCESSOR_LIST` to keep ranks aligned with OpenMP threads and NUMA nodes.
- **Ship smaller production containers:** compile your binaries in `docker.io/intel/oneapi-toolkit:2026.3.0-devel-ubuntu26.04`, then copy the compiled executable into `docker.io/intel/oneapi-runtime:2026.3.0-devel-ubuntu26.04` for deployment.
