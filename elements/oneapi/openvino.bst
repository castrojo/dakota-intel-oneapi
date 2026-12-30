kind: cmake

# OpenVINO inference runtime with CPU and NPU plugins.
# Pinned to 2026.3.1 to match intel-npu-driver v1.38.0's compatibility matrix.
# GPU plugin is disabled until IGC / NEO compute-runtime are packaged.
# Uses git_repo + git_module instead of kind: git so dulwich never triggers
# host git-lfs smudge filters on docs/ SVG assets.

(?):
- arch != 'x86_64':
    (!): OpenVINO sysext build requires x86_64

build-depends:
- core/sandbox-tools.bst
- freedesktop-sdk.bst:public-stacks/buildsystem-cmake.bst
- gnome-build-meta.bst:freedesktop-sdk-extra.bst:components/boost.bst
- oneapi/onetbb.bst
- oneapi/intel-level-zero.bst
- oneapi/intel-npu-driver.bst
- freedesktop-sdk.bst:components/grep.bst
- freedesktop-sdk.bst:components/sed.bst
- freedesktop-sdk.bst:components/python3.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/libdrm.bst

sources:
- kind: git_repo
  url: github:openvinotoolkit/openvino.git
  track: '2026.3.1'
  ref: 2026.3.1-0-g759c5a6ab8c066af5f4bc5ebd04643706012a37d
- kind: git_module
  url: github:openvinotoolkit/oneDNN.git
  path: src/plugins/intel_cpu/thirdparty/onednn
  ref: f82d833de6f13fac4bb1926d521ca8fec4f4ae01
- kind: git_module
  url: github:herumi/xbyak.git
  path: thirdparty/xbyak
  ref: 0d67fd1530016b7c56f3cd74b3fca920f4c3e2b4
- kind: git_module
  url: github:madler/zlib.git
  path: thirdparty/zlib/zlib
  ref: 51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf
- kind: git_module
  url: github:zeux/pugixml.git
  path: thirdparty/pugixml
  ref: ee86beb30e4973f5feffe3ce63bfa4fbadf72f38
- kind: git_module
  url: github:gflags/gflags.git
  path: thirdparty/gflags/gflags
  ref: e171aa2d15ed9eb17054558e0b3a6a413bb01067
- kind: git_module
  url: github:onnx/onnx.git
  path: thirdparty/onnx/onnx
  ref: e709452ef2bbc1d113faf678c24e6d3467696e83
- kind: git_module
  url: github:protocolbuffers/protobuf.git
  path: thirdparty/protobuf/protobuf
  ref: f0dc78d7e6e331b8c6bb2d5283e06aa26883ca7c
- kind: git_module
  url: github:intel/ittapi.git
  path: thirdparty/ittapi/ittapi
  ref: ca45fef1a12cef3316e6ff362a4d36571270e392
- kind: git_module
  url: github:nlohmann/json.git
  path: thirdparty/json/nlohmann_json
  ref: 9cca280a4d0ccf0c08f47a99aa71d1b0e52f8d03
- kind: git_module
  url: github:google/flatbuffers.git
  path: thirdparty/flatbuffers/flatbuffers
  ref: 595bf0007ab1929570c7671f091313c8fc20644e
- kind: git_module
  url: github:google/snappy.git
  path: thirdparty/snappy
  ref: 2c94e11145f0b7b184b831577c93e5a41c4c0346
- kind: git_module
  url: github:openvinotoolkit/mlas.git
  path: src/plugins/intel_cpu/thirdparty/mlas
  ref: d1bc25ec4660cddd87804fcf03b2411b5dfb2e94
- kind: git_module
  url: github:oneapi-src/level-zero.git
  path: thirdparty/level_zero/level-zero
  ref: b77ced661af97104f5cda03d49596274392f6aa4
- kind: git_module
  url: github:intel/level-zero-npu-extensions.git
  path: src/plugins/intel_npu/thirdparty/level-zero-ext
  ref: f9ad3bf89c2418d714aef2e6b96a5aafb12a1971
- kind: git_module
  url: github:jbeder/yaml-cpp.git
  path: src/plugins/intel_npu/thirdparty/yaml-cpp
  ref: da82fd982c260e7f335ce5acbceff24b270544d1
- kind: git_module
  url: github:openvinotoolkit/telemetry.git
  path: thirdparty/telemetry
  ref: 8abddc3dbc8beb04a39b5ea40cbba5020317102f
- kind: git_module
  url: github:libxsmm/libxsmm.git
  path: src/plugins/intel_cpu/thirdparty/libxsmm
  ref: 13df674c4b73a1b84f6456de8595903ebfbb43e0

variables:
  strip-binaries: ''
  cmake-local: >-
    -DCMAKE_BUILD_TYPE=Release
    -DBUILD_SHARED_LIBS=ON
    -DENABLE_INTEL_CPU=ON
    -DENABLE_INTEL_NPU=ON
    -DENABLE_INTEL_GPU=OFF
    -DENABLE_PYTHON=OFF
    -DENABLE_SAMPLES=ON
    -DENABLE_TESTS=OFF
    -DENABLE_WHEEL=OFF
    -DTHREADING=TBB
    -DENABLE_SYSTEM_TBB=ON
    -DENABLE_TBBBIND_2_5=OFF
    -DENABLE_JS=OFF
    -DENABLE_OV_ONNX_FRONTEND=ON
    -DENABLE_OV_TF_FRONTEND=ON

config:
  install-commands:
    (>):
    - |
      set -euo pipefail
      mkdir -p '%{install-root}%{bindir}'
      for tool in benchmark_app hello_query_device; do
        src="$(find bin -type f -name "$tool" -executable | head -n 1 || true)"
        if [ -n "$src" ]; then
          install -Dm755 "$src" '%{install-root}%{bindir}/'"$tool"
        fi
      done
      install -Dm644 LICENSE '%{install-root}%{datadir}/licenses/openvino/LICENSE'
