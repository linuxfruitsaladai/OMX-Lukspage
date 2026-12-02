#!/bin/bash
set -euo pipefail

UI_ROOT="/usr/local/share/omx-lukspage"
HOOK_DEST="/etc/initcpio/install/omx-lukspage"
DROPIN_DEST="/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"

REBUILD=1
if [[ "${1:-}" == "--no-rebuild" ]]; then
  REBUILD=0
elif [[ -n "${1:-}" ]]; then
  echo "Usage: sudo $0 [--no-rebuild]" >&2
  exit 2
fi

if (( EUID != 0 )); then
  echo "Error: run uninstall.sh as root: sudo /usr/local/share/omx-lukspage/uninstall.sh" >&2
  exit 1
fi

echo "Removing OMX-Lukspage bundle, hook, and drop-in..."
rm -f "$DROPIN_DEST" "$HOOK_DEST"
rm -rf "$UI_ROOT" "${UI_ROOT}.old"

if (( REBUILD )); then
  echo "Rebuilding boot images to restore stock omarchy-splash..."
  omarchy-update-boot-splash
  echo "Done. Stock omarchy-splash restored."
else
  echo "Removed OMX-Lukspage (--no-rebuild). Run 'sudo omarchy-update-boot-splash' to rebuild boot images."
fi
