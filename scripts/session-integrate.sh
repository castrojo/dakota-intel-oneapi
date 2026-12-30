#!/usr/bin/env bash
# Integrate (or remove) the Intel oneAPI stack in the calling user's live desktop
# session without requiring logout/relogin for CLI tools and menu integration:
#   - ensures Homebrew bin is on systemd --user / D-Bus PATH
#   - triggers brew-preinstall immediately so llmman & runme install/reconcile now
#   - adds/removes "Intel oneAPI Documentation" in the GNOME Custom Command Menu
set -euo pipefail

ACTION="${1:-}"
if [ "$ACTION" != "install" ] && [ "$ACTION" != "uninstall" ]; then
  echo "Usage: $0 install|uninstall" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BREWFILE="/usr/share/ublue-os/homebrew/preinstall.d/intel-oneapi.Brewfile"
BREW_BIN="/home/linuxbrew/.linuxbrew/bin/brew"

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ ! -S "/run/user/$(id -u)/bus" ]; then
  echo "NOTE: No desktop D-Bus session bus detected; skipping live session integration."
  echo "      Run '$0 $ACTION' from your desktop user session."
  exit 0
fi

get_user_env() {
  local key="$1"
  systemctl --user show-environment 2>/dev/null | awk -F= -v k="$key" '$1 == k { sub(/^[^=]*=/, ""); print; exit }' || true
}

run_brew_preinstall() {
  if systemctl --user cat brew-preinstall.service >/dev/null 2>&1; then
    echo "Running brew-preinstall.service..."
    systemctl --user start brew-preinstall.service || \
      echo "NOTE: brew-preinstall.service will retry automatically (check: journalctl --user -u brew-preinstall.service)."
  elif [ -x /usr/libexec/brew-preinstall ]; then
    echo "Running /usr/libexec/brew-preinstall..."
    /usr/libexec/brew-preinstall || \
      echo "NOTE: brew-preinstall exited non-zero; retry later or run 'brew install llmmanorg/tap/llmman runme'."
  elif [ "$ACTION" = "install" ] && [ -x "$BREW_BIN" ] && [ -f "$BREWFILE" ]; then
    echo "Installing llmman and runme from $BREWFILE..."
    (
      "$BREW_BIN" tap llmmanorg/tap &&
      "$BREW_BIN" trust llmmanorg/tap &&
      "$BREW_BIN" bundle --file="$BREWFILE"
    ) || echo "NOTE: brew bundle exited non-zero; run 'brew install llmmanorg/tap/llmman runme' to retry."
  else
    echo "NOTE: brew-preinstall not available; skipping automatic llmman/runme reconciliation."
  fi
}

update_env_list() {
  local mode="$1"
  local current="$2"
  shift 2
  python3 -c '
import sys
mode = sys.argv[1]
raw = sys.argv[2]
targets = sys.argv[3:]
parts = [p for p in raw.split(":") if p]
if mode == "add":
    for t in reversed(targets):
        if t and t not in parts:
            parts.insert(0, t)
elif mode == "remove":
    parts = [p for p in parts if p not in targets]
print(":".join(parts))
' "$mode" "$current" "$@"
}

if [ "$ACTION" = "install" ]; then
  # 1. Ensure Homebrew bin is visible in the live user session
  if [ -d /home/linuxbrew/.linuxbrew/bin ]; then
    cur_path="$(get_user_env PATH)"
    [ -n "$cur_path" ] || cur_path="/usr/local/bin:/usr/bin:/bin"
    new_path="$(update_env_list add "$cur_path" "/home/linuxbrew/.linuxbrew/bin")"
    systemctl --user set-environment "PATH=$new_path" 2>/dev/null || true
    if command -v dbus-update-activation-environment >/dev/null 2>&1; then
      dbus-update-activation-environment --systemd "PATH=$new_path" 2>/dev/null || true
    fi
    echo "Updated live session PATH with /home/linuxbrew/.linuxbrew/bin."
  fi

  # 2. Trigger brew-preinstall immediately so llmman and runme install right away
  run_brew_preinstall

  # 3. Wire "Intel oneAPI Documentation" into the GNOME command menu (slot 21)
  "$SCRIPT_DIR/menu-entry.sh" install
else
  # 1. Remove "Intel oneAPI Documentation" from the GNOME command menu
  "$SCRIPT_DIR/menu-entry.sh" uninstall

  # 2. Reconcile brew-preinstall (must run after systemd-sysext unmerge)
  run_brew_preinstall
fi
