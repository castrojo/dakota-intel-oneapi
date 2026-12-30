kind: cmake

# oneAPI Level Zero loader and headers.
# Pinned to v1.32.0 to match intel-npu-driver v1.38.0's compatibility matrix.
# Newer Level Zero releases add dditable fields that npu-driver v1.38.0 does
# not populate.

build-depends:
- core/sandbox-tools.bst
- freedesktop-sdk.bst:public-stacks/buildsystem-cmake.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

sources:
- kind: tar
  url: github_files:oneapi-src/level-zero/archive/refs/tags/v1.32.0.tar.gz
  ref: b658d3be89b2ea3c5e6b3214592acb58a4875e738184b1a4cc7e9cf878b5f7b9

variables:
  strip-binaries: ''
  cmake-local: >-
    -DCMAKE_INSTALL_PREFIX=/usr
    -DCMAKE_BUILD_TYPE=Release

config:
  install-commands:
    (>):
    - install -Dm644 LICENSE '%{install-root}%{datadir}/licenses/intel-level-zero/LICENSE'
