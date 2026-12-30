# Drop-in systemd-sysext payload for Intel oneAPI (Level Zero + Intel NPU
# driver & compiler + oneTBB + OpenVINO CPU/NPU runtime) on Project Bluefin
# Dakota. Repacks official SHA-256-pinned Intel Linux x86_64 binaries and
# builds only the two small C++ sample tools (hello_query_device, benchmark_app).
# Zero collisions with Dakota's /usr/sbin -> bin symlink, /etc, or host files.
kind: manual

sources:
- kind: tar
  url: openvino_storage:repositories/openvino/packages/2026.5.1/linux/openvino_toolkit_ubuntu26_2026.5.1.23908.ab249a03430_x86_64.tgz
  ref: 017f02ec14ca05fd9bbe450d136984ea36c921b328e0e60ca2018847713089f5
  directory: openvino
- kind: tar
  base-dir: ''
  url: github_files:intel/linux-npu-driver/releases/download/v1.39.1/linux-npu-driver-v1.39.1.20261119-44517102376-ubuntu2604.tar.gz
  ref: 8003e3edc70ba5e4015df3c526a263fc950ee451d05d10c32813debad8957e96
  directory: npu-driver
- kind: remote
  url: github_files:oneapi-src/level-zero/releases/download/v1.34.0/libze1_1.34.0+u24.04_amd64.deb
  ref: 45210e4549cd965ad7b9f160eefe53cbcdba01af341bea7ac7ba0aedeeb613ba
  directory: level-zero
- kind: local
  path: files/70-intel-npu.rules
- kind: local
  path: files/99-intel-oneapi-limits.conf
- kind: local
  path: files/intel-oneapi.tmpfiles.conf
- kind: local
  path: files/intel-oneapi-status
- kind: local
  path: files/intel-oneapi.Brewfile
- kind: local
  path: files/openvino-model-server.container
- kind: local
  path: scripts/menu-entry.sh
- kind: local
  path: files/50-intel-oneapi-menu.sh
- kind: local
  path: files/intel-oneapi-menu.service

(?):
- arch != 'x86_64':
    (!): Intel oneAPI requires x86_64

build-depends:
- core/sandbox-tools.bst
- oneapi/docs.bst
- freedesktop-sdk.bst:public-stacks/buildsystem-cmake.bst
- freedesktop-sdk.bst:components/ninja.bst
- freedesktop-sdk.bst:components/binutils.bst
- freedesktop-sdk.bst:components/tar.bst
- freedesktop-sdk.bst:components/zstd.bst
- freedesktop-sdk.bst:components/xz.bst
- freedesktop-sdk.bst:components/findutils.bst
- freedesktop-sdk.bst:components/grep.bst
- freedesktop-sdk.bst:components/libdrm.bst

variables:
  (@): include/sysext-variables.yml
  strip-binaries: ''
  extension: intel-oneapi
  extension-version: '2026.12.29'
  sysext-id-field: '_any'
  (?):
  - sysext_catalog_mode:
      sysext-id-field: '%{sysext-os-id}'

config:
  build-commands:
  - |
    set -euo pipefail
    extract_deb() {
      local deb="$1"
      local dest="$2"
      local work
      work="$(mktemp -d)"
      mkdir -p "$dest"
      (cd "$work" && ar x "$deb")
      if [ -f "$work/data.tar.zst" ]; then
        tar --zstd -xf "$work/data.tar.zst" -C "$dest"
      elif [ -f "$work/data.tar.xz" ]; then
        tar -xJf "$work/data.tar.xz" -C "$dest"
      elif [ -f "$work/data.tar.gz" ]; then
        tar -xzf "$work/data.tar.gz" -C "$dest"
      else
        tar -xf "$work"/data.tar.* -C "$dest"
      fi
      rm -rf "$work"
    }

    extract_deb "$PWD"/level-zero/libze1_*.deb "$PWD/extracted/level-zero"
    # Explicitly skip intel-fw-npu_*.deb (firmware) and *-dbgsym_*.ddeb (debug symbols).
    extract_deb "$PWD"/npu-driver/intel-level-zero-npu_*.deb "$PWD/extracted/npu-driver"
    extract_deb "$PWD"/npu-driver/intel-driver-compiler-npu_*.deb "$PWD/extracted/npu-driver"

    echo "=== Extracted Level Zero libs ==="
    find "$PWD/extracted/level-zero/usr/lib" -maxdepth 3 | sort
    echo "=== Extracted NPU driver & compiler libs ==="
    find "$PWD/extracted/npu-driver/usr/lib" -maxdepth 3 | sort

    # Build only the two tiny C++ sample tools against the prebuilt OpenVINO SDK.
    # Pass -rpath-link so ld finds OpenVINO's bundled libtbb.so.12 during link.
    cmake -S openvino/samples/cpp -B build-samples -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DOpenVINO_DIR="$PWD/openvino/runtime/cmake" \
      -DCMAKE_EXE_LINKER_FLAGS="-Wl,-rpath-link,$PWD/openvino/runtime/3rdparty/tbb/lib"
    cmake --build build-samples --parallel %{max-jobs} --target hello_query_device benchmark_app

  install-commands:
  - |
    set -euo pipefail
    root='%{install-root}'
    usr="$root/usr"
    libdir='%{install-root}%{libdir}'
    licenses="$usr/share/licenses/%{extension}"
    mkdir -p "$usr/bin" "$libdir" "$licenses" \
      "$usr/lib/udev/rules.d" \
      "$usr/lib/tmpfiles.d" \
      "$usr/lib/extension-release.d" \
      "$usr/share/%{extension}"

    install -Dm644 70-intel-npu.rules "$usr/lib/udev/rules.d/70-intel-npu.rules"
    install -Dm644 99-intel-oneapi-limits.conf "$usr/share/%{extension}/99-intel-oneapi-limits.conf"
    install -Dm644 intel-oneapi.tmpfiles.conf "$usr/lib/tmpfiles.d/%{extension}.conf"
    install -Dm755 intel-oneapi-status "$usr/bin/intel-oneapi-status"
    install -Dm644 openvino-model-server.container "$usr/share/%{extension}/quadlets/openvino-model-server.container"
    install -Dm644 intel-oneapi.Brewfile "$usr/share/ublue-os/homebrew/preinstall.d/intel-oneapi.Brewfile"
    install -Dm755 menu-entry.sh "$usr/libexec/intel-oneapi-menu"
    install -Dm755 50-intel-oneapi-menu.sh "$usr/share/ublue-os/user-setup.hooks.d/50-intel-oneapi-menu.sh"
    install -Dm644 intel-oneapi-menu.service "$usr/lib/systemd/user/intel-oneapi-menu.service"
    mkdir -p "$usr/lib/systemd/user/graphical-session.target.wants"
    ln -sf ../intel-oneapi-menu.service "$usr/lib/systemd/user/graphical-session.target.wants/intel-oneapi-menu.service"

    # Offline self-contained HTML documentation and Runme runbooks
    mkdir -p "$usr/share/doc"
    cp -a /usr/share/doc/intel-oneapi "$usr/share/doc/"

    for tool in benchmark_app hello_query_device; do
      src="$(find build-samples -type f -name "$tool" -executable | head -n 1 || true)"
      if [ -n "$src" ]; then
        install -Dm755 "$src" "$usr/bin/$tool"
      else
        echo "ERROR: missing built sample binary $tool" >&2
        find build-samples -maxdepth 4 >&2 || true
        exit 1
      fi
    done

    # Stage prebuilt OpenVINO runtime libs (skip GPU plugin until NEO/IGC OpenCL is packaged).
    for f in openvino/runtime/lib/intel64/libopenvino*.so*; do
      case "$(basename "$f")" in
        libopenvino_intel_gpu_plugin.so*) continue ;;
      esac
      cp -a "$f" "$libdir/"
    done

    # Stage bundled oneTBB and hwloc runtime libs.
    for pat in libtbb.so libtbbmalloc.so libtbbmalloc_proxy.so libtbbbind_2_5.so libhwloc.so; do
      for f in openvino/runtime/3rdparty/tbb/lib/"${pat}"*; do
        if [ -e "$f" ] || [ -L "$f" ]; then
          cp -a "$f" "$libdir/"
        fi
      done
    done

    # Stage prebuilt Level Zero loader and NPU driver + compiler libs.
    for f in extracted/level-zero/usr/lib/x86_64-linux-gnu/libze_*.so*; do
      if [ -e "$f" ] || [ -L "$f" ]; then
        cp -a "$f" "$libdir/"
      fi
    done
    for f in extracted/npu-driver/usr/lib/x86_64-linux-gnu/lib*.so*; do
      if [ -e "$f" ] || [ -L "$f" ]; then
        cp -a "$f" "$libdir/"
      fi
    done

    # Stage licenses.
    mkdir -p "$licenses/openvino" "$licenses/intel-level-zero" "$licenses/intel-npu-driver"
    if [ -d openvino/docs/licensing ]; then
      cp -a openvino/docs/licensing/. "$licenses/openvino/"
    fi
    for f in extracted/level-zero/usr/share/doc/*/copyright; do
      if [ -f "$f" ]; then
        pkg="$(basename "$(dirname "$f")")"
        install -Dm644 "$f" "$licenses/intel-level-zero/${pkg}.copyright"
      fi
    done
    for f in extracted/npu-driver/usr/share/doc/*/copyright; do
      if [ -f "$f" ]; then
        pkg="$(basename "$(dirname "$f")")"
        install -Dm644 "$f" "$licenses/intel-npu-driver/${pkg}.copyright"
      fi
    done

    # extension-release metadata (no IMAGE_ID/IMAGE_VERSION — those match the HOST os-release)
    cat >"$usr/lib/extension-release.d/extension-release.%{extension}" <<EOF
    ID=%{sysext-id-field}
    ARCHITECTURE=%{sysext-arch}
    SYSEXT_SCOPE=system
    SYSEXT_ID=%{extension}
    SYSEXT_VERSION_ID=%{extension-version}
    EXTENSION_RELOAD_MANAGER=1
    EOF
    if [ '%{sysext-id-field}' != '_any' ]; then
      echo "SYSEXT_LEVEL=%{sysext-level}" >>"$usr/lib/extension-release.d/extension-release.%{extension}"
    fi

    # Safety invariants: never shadow /usr/sbin, /usr/lib/os-release, /etc, or host gschemas
    for forbidden in \
      "$root/etc" \
      "$usr/sbin" \
      "$usr/lib/os-release" \
      "$usr/share/glib-2.0/schemas"
    do
      if [ -e "$forbidden" ]; then
        echo "ERROR: Forbidden path in sysext tree: $forbidden" >&2
        exit 1
      fi
    done

    # Normalize permissions to match sysext invariants
    chmod -R u=rwX,go=rX "$usr"
    chmod 0755 "$usr/bin/"*
    find "$licenses" -type f -exec chmod 0644 {} +

    for req in libopenvino.so libopenvino_intel_npu_compiler.so libze_loader.so.1 libze_intel_npu.so.1 libtbb.so.12; do
      test -e "$libdir/$req" || {
        echo "ERROR: $req missing from $libdir" >&2
        ls -la "$libdir" >&2
        exit 1
      }
    done
    if ! ls "$libdir"/libopenvino.so.[0-9]* >/dev/null 2>&1; then
      echo "ERROR: versioned libopenvino.so.* missing from $libdir" >&2
      ls -la "$libdir" >&2
      exit 1
    fi

    echo "=== Staged intel-oneapi tree ==="
    find "$root" -mindepth 1 | sort

    echo "=== Shared library check (ldd) ==="
    for tool in benchmark_app hello_query_device; do
      echo "--- ldd $tool ---"
      out="$(LD_LIBRARY_PATH="$libdir" ldd "$usr/bin/$tool")"
      echo "$out"
      if echo "$out" | grep -q 'not found'; then
        echo "ERROR: missing shared library for $tool" >&2
        exit 1
      fi
    done

    echo "=== Smoke test (hello_query_device) ==="
    LD_LIBRARY_PATH="$libdir" "$usr/bin/hello_query_device"
