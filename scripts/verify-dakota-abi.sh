#!/usr/bin/env bash
# Run INSIDE a real Project Bluefin Dakota container to verify ABI compatibility,
# zero /usr file collisions, shared library loading, and runtime smoke tests.
set -euo pipefail

STAGE_DIR="${1:?Usage: verify-dakota-abi.sh <stage-dir>}"
if [ ! -d "$STAGE_DIR/usr" ]; then
  echo "ERROR: $STAGE_DIR/usr does not exist" >&2
  exit 1
fi

ARCH="$(uname -m)"
GNU_ARCH="${ARCH}-linux-gnu"
export LD_LIBRARY_PATH="$STAGE_DIR/usr/lib/${GNU_ARCH}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

echo "=== Host OS ==="
cat /usr/lib/os-release

echo "=== Checking for forbidden paths ==="
for forbidden in "$STAGE_DIR/etc" "$STAGE_DIR/usr/sbin" "$STAGE_DIR/usr/lib/os-release" "$STAGE_DIR/usr/share/glib-2.0/schemas"; do
  if [ -e "$forbidden" ]; then
    echo "ERROR: Forbidden path in stage: $forbidden" >&2
    exit 1
  fi
done

echo "=== Checking for /usr file collisions against Dakota ==="
collisions=0
while IFS= read -r -d '' file; do
  rel="${file#"$STAGE_DIR"}"
  if [ -e "$rel" ] || [ -L "$rel" ]; then
    echo "COLLISION: $rel already exists in Dakota!" >&2
    collisions=$((collisions + 1))
  fi
done < <(find "$STAGE_DIR/usr" \( -type f -o -type l \) -print0)
if [ "$collisions" -gt 0 ]; then
  echo "ERROR: Found $collisions file collisions with Dakota /usr" >&2
  exit 1
fi
echo "Zero /usr file collisions."

echo "=== Checking ldd for all ELF binaries and shared libraries ==="
missing=0
while IFS= read -r -d '' obj; do
  if [ "$(od -An -tx1 -N4 "$obj" 2>/dev/null | tr -d ' \n')" = "7f454c46" ]; then
    if out="$(ldd "$obj" 2>&1)"; then
      if grep -q 'not found' <<< "$out"; then
        echo "MISSING LIB in $obj:" >&2
        grep 'not found' <<< "$out" >&2
        missing=$((missing + 1))
      fi
    else
      echo "ldd failed for $obj: $out" >&2
      missing=$((missing + 1))
    fi
  fi
done < <(find "$STAGE_DIR/usr/bin" "$STAGE_DIR/usr/lib/${GNU_ARCH}" -maxdepth 1 -type f -print0 2>/dev/null)
if [ "$missing" -gt 0 ]; then
  echo "ERROR: $missing ELF objects have unresolved shared libraries on Dakota" >&2
  exit 1
fi
echo "All ELF binaries and shared libraries resolve cleanly against Dakota + bundled sysext libs."

echo "=== Smoke-testing hello_query_device and benchmark_app ==="
QUERY_OUT="$("$STAGE_DIR/usr/bin/hello_query_device")"
echo "$QUERY_OUT"
if ! grep -q 'CPU' <<< "$QUERY_OUT"; then
  echo "ERROR: Expected hello_query_device output to mention CPU" >&2
  exit 1
fi
"$STAGE_DIR/usr/bin/benchmark_app" -h >/dev/null
echo "benchmark_app -h succeeded."
bash -n "$STAGE_DIR/usr/bin/intel-oneapi-status"

echo "=== Checking host integration files (udev, tmpfiles, limits, quadlet, brewfile, docs) ==="
test -f "$STAGE_DIR/usr/lib/udev/rules.d/70-intel-npu.rules"
test -f "$STAGE_DIR/usr/lib/tmpfiles.d/intel-oneapi.conf"
test -f "$STAGE_DIR/usr/share/intel-oneapi/99-intel-oneapi-limits.conf"
test -f "$STAGE_DIR/usr/share/intel-oneapi/quadlets/openvino-model-server.container"
test -f "$STAGE_DIR/usr/share/ublue-os/homebrew/preinstall.d/intel-oneapi.Brewfile"
test -f "$STAGE_DIR/usr/share/doc/intel-oneapi/index.html"
test -f "$STAGE_DIR/usr/share/doc/intel-oneapi/runbooks/01-get-started.md"
test -f "$STAGE_DIR/usr/share/doc/intel-oneapi/runbooks/04-openvino-and-npu.md"
test -x "$STAGE_DIR/usr/libexec/intel-oneapi-menu"
test -x "$STAGE_DIR/usr/share/ublue-os/user-setup.hooks.d/50-intel-oneapi-menu.sh"
test -f "$STAGE_DIR/usr/lib/systemd/user/intel-oneapi-menu.service"
test -L "$STAGE_DIR/usr/lib/systemd/user/graphical-session.target.wants/intel-oneapi-menu.service"
echo "Dakota ABI verification passed."
