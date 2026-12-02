#!/bin/bash
set -euo pipefail

UI_ROOT="/usr/local/share/omx-lukspage"
HOOK_DEST="/etc/initcpio/install/omx-lukspage"
DROPIN_DEST="/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"

REBUILD=1
AS_ROOT=0

while (($# > 0)); do
  case "$1" in
    --no-rebuild)
      REBUILD=0
      ;;
    --as-root)
      AS_ROOT=1
      ;;
    *)
      echo "Usage: $0 [--no-rebuild]" >&2
      exit 2
      ;;
  esac
  shift
done

if (( EUID != 0 )); then
  if (( AS_ROOT )); then
    echo "Error: privilege escalation failed." >&2
    exit 1
  fi
  SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
  args=(--as-root)
  (( REBUILD == 0 )) && args+=(--no-rebuild)
  exec sudo -- /bin/bash "$SCRIPT_PATH" "${args[@]}"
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
