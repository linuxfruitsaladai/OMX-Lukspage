#!/bin/bash
set -euo pipefail

UI_ROOT="/usr/local/share/omx-lukspage"
HOOK_DEST="/etc/initcpio/install/omx-lukspage"
DROPIN_DEST="/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"

REBUILD=1
if [[ "${1:-}" == "--no-rebuild" ]]; then
  REBUILD=0
elif [[ -n "${1:-}" ]]; then
  echo "Usage: $0 [--no-rebuild]" >&2
  exit 2
fi

run_root() {
  if (( EUID == 0 )); then
    "$@"
  else
    sudo "$@"
  fi
}

echo "Removing OMX-Lukspage hook and UI files..."
run_root rm -f "$DROPIN_DEST" "$HOOK_DEST"
run_root rm -rf "$UI_ROOT"

if (( REBUILD )); then
  echo "Rebuilding boot images to restore stock omarchy-splash..."
  run_root omarchy-update-boot-splash
  echo "Done. Stock omarchy-splash restored."
else
  echo "Removed OMX-Lukspage (--no-rebuild). Run 'sudo omarchy-update-boot-splash' to rebuild boot images."
fi
