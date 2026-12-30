#!/usr/bin/env bash
# Ensure "Intel oneAPI Documentation" (slot 21) is registered in the user's
# GNOME Custom Command Menu when the intel-oneapi sysext is merged.
set -euo pipefail
if [ -x /usr/libexec/intel-oneapi-menu ] && [ -r /usr/share/doc/intel-oneapi/index.html ]; then
  /usr/libexec/intel-oneapi-menu install
fi
