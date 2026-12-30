kind: cmake

# Intel NPU userspace Level Zero driver (intel/linux-npu-driver).
# Built from source with git submodules checked out.

(?):
- arch != 'x86_64':
    (!): Intel NPU driver requires x86_64

build-depends:
- core/sandbox-tools.bst
- freedesktop-sdk.bst:public-stacks/buildsystem-cmake.bst
- gnome-build-meta.bst:freedesktop-sdk-extra.bst:components/boost.bst
- oneapi/intel-level-zero.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/libdrm.bst

sources:
- kind: git
  url: github:intel/linux-npu-driver.git
  track: v1.38.0
  checkout-submodules: true
  ref: aea583dcd86a4723a8d3bb06ad94b6eb2f80c6f2

variables:
  strip-binaries: ''
  # -U_FORTIFY_SOURCE: fdsdk sets =3 globally while npu-driver sets =2.
  # -Wno-error=missing-field-initializers: v1.38.0 leaves newer Level Zero
  # dditable extension slots NULL to mark them unimplemented.
  cmake-local: >-
    -DENABLE_NPU_COMPILER_BUILD=OFF
    -DENABLE_NPU_TESTS=OFF
    -DCMAKE_BUILD_TYPE=Release
    -DBUILD_SHARED_LIBS=ON
    "-DCMAKE_C_FLAGS=-U_FORTIFY_SOURCE"
    "-DCMAKE_CXX_FLAGS=-U_FORTIFY_SOURCE -Wno-error=missing-field-initializers"

config:
  install-commands:
    (>):
    - install -Dm644 LICENSE.md '%{install-root}%{datadir}/licenses/intel-npu-driver/LICENSE.md'
