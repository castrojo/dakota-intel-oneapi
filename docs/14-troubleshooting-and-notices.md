---
title: Troubleshooting & Notices
section: Manage & Reference
description: Fixes for Intel NPU detection, memlock limits, Podman permissions, overlayfs depth limits, and dm-verity verification, plus licenses and attribution.
order: 42
runme:
  version: v3
skipPrompts: true
---

# Troubleshooting & Notices

## `NPU` Does Not Appear in `hello_query_device`

Check that the [Intel Linux NPU Driver](https://github.com/intel/linux-npu-driver) (`intel_vpu`) kernel module is loaded and the device node exists:

```bash {"name":"troubleshoot-npu","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
ls -l /dev/accel/accel* 2>/dev/null || echo "No /dev/accel/accel* device present"
ls -d /sys/module/intel_vpu 2>/dev/null || echo "intel_vpu module not loaded"
journalctl -k -g intel_vpu -n 20 --no-pager || true
```

If the device exists, reload udev rules and retrigger the subsystem:

```bash {"name":"troubleshoot-udev","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=accel
```

## NPU Compilation Fails with `ENOMEM` / Locked Memory Error

Intel NPU DMA weight pinning needs `memlock unlimited`. Ensure the limits file is present, then log out and back in:

```bash {"name":"troubleshoot-memlock","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/intel-oneapi.conf
cat /etc/security/limits.d/99-intel-oneapi-limits.conf
ulimit -l
```

## Permission Denied Accessing `/dev/accel` or `/dev/dri` in Podman

Always pass `--group-add keep-groups` alongside `--device /dev/accel` or `--device /dev/dri` so rootless Podman keeps your host `render` and `video` groups.

## `llmman` or `runme` Is Not Installed Yet

Run the Homebrew preinstall service manually and check its log if needed:

```bash {"name":"troubleshoot-brew","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
systemctl --user start brew-preinstall.service
journalctl --user -u brew-preinstall.service -n 40 --no-pager
```

## `bootc usr-overlay` Conflict

Linux limits overlayfs stacking depth to `FILESYSTEM_MAX_STACK_DEPTH = 2`. Do not enable `bootc usr-overlay` at the same time as `systemd-sysext` (see [`bootc` Documentation](https://bootc-dev.github.io/bootc/) and [Project Bluefin Docs](https://docs.projectbluefin.io/)).

## Expected `dm-verity` `-ENOKEY` Log Message

Mounting a third-party signed sysext logs `verity: Root hash verification failed (-ENOKEY)` because the kernel keyring only trusts the Secure Boot key. `systemd-sysext` then verifies the signature against `/etc/verity.d/intel-oneapi-sysext-verity.crt` and mounts the verified image.

## Licenses & Attribution

Full license texts for OpenVINO, oneAPI Level Zero, and the Intel Linux NPU driver are installed at `/usr/share/licenses/intel-oneapi/`.

This is **independent Project Bluefin documentation** and is not affiliated with or endorsed by Intel Corporation. For official specifications and guides, visit the [Intel oneAPI Documentation Hub](https://www.intel.com/content/www/us/en/developer/tools/oneapi/documentation.html), the [UXL Foundation oneAPI Specification](https://oneapi-spec.uxlfoundation.org/), and [OpenVINO 2026 Documentation](https://docs.openvino.ai/2026/index.html). Intel®, oneAPI, OpenVINO™, Core™ Ultra, Arc™, Xeon®, VTune™, and Intel Advisor are trademarks or registered trademarks of Intel Corporation.
