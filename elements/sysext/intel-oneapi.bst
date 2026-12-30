# Drop-in systemd-sysext payload for Intel oneAPI (Level Zero + Intel NPU
# driver + oneTBB + OpenVINO CPU/NPU runtime) on Project Bluefin Dakota.
# Zero collisions with Dakota's /usr/sbin -> bin symlink, /etc, or host files.
kind: manual

sources:
- kind: local
  path: files/70-intel-npu.rules
- kind: local
  path: files/99-intel-oneapi-limits.conf
- kind: local
  path: files/intel-oneapi.tmpfiles.conf

(?):
- arch != 'x86_64':
    (!): Intel oneAPI requires x86_64

build-depends:
- core/sandbox-tools.bst
- freedesktop-sdk.bst:components/findutils.bst
- freedesktop-sdk.bst:components/grep.bst
- oneapi/intel-level-zero.bst
- oneapi/intel-npu-driver.bst
- oneapi/onetbb.bst
- oneapi/openvino.bst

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

    cd /usr

    for tool in benchmark_app hello_query_device; do
      if [ -x "bin/$tool" ]; then
        install -Dm755 "bin/$tool" "$usr/bin/$tool"
      else
        echo "ERROR: missing /usr/bin/$tool" >&2
        ls -la bin/ >&2 || true
        exit 1
      fi
    done

    for pat in libze_loader.so libze_validation_layer.so libze_tracing_layer.so \
        libze_intel_npu.so libtbb libopenvino; do
      for f in "runtime/lib/intel64/${pat}"* "lib/x86_64-linux-gnu/${pat}"* "lib/${pat}"*; do
        if [ -e "$f" ] || [ -L "$f" ]; then
          cp -a "$f" "$libdir/"
        fi
      done
    done

    for lic in intel-level-zero intel-npu-driver onetbb openvino; do
      if [ -d "share/licenses/$lic" ]; then
        cp -a "share/licenses/$lic" "$licenses/"
      fi
    done

    # extension-release metadata
    cat >"$usr/lib/extension-release.d/extension-release.%{extension}" <<EOF
    ID=%{sysext-id-field}
    ARCHITECTURE=%{sysext-arch}
    SYSEXT_SCOPE=system
    SYSEXT_ID=%{extension}
    SYSEXT_VERSION_ID=%{extension-version}
    IMAGE_ID=%{extension}
    IMAGE_VERSION=%{extension-version}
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

    test -e "$libdir/libopenvino.so.2631" || {
      echo "ERROR: libopenvino.so.2631 missing from $libdir" >&2
      exit 1
    }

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
