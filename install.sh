#!/bin/bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UI_SRC="$SRC_DIR/ui"
HOOK_SRC="$SRC_DIR/hook/omx-lukspage"
DROPIN_SRC="$SRC_DIR/hook/zz-omx-lukspage.conf"

UI_DEST="/usr/local/share/omx-lukspage/ui"
HOOK_DEST="/etc/initcpio/install/omx-lukspage"
DROPIN_DEST="/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"

REBUILD=1
if [[ "${1:-}" == "--no-rebuild" ]]; then
  REBUILD=0
elif [[ -n "${1:-}" ]]; then
  echo "Usage: $0 [--no-rebuild]" >&2
  exit 2
fi

if [[ ! -d "$UI_SRC" || ! -f "$UI_SRC/shell.qml" || ! -f "$UI_SRC/Splash.qml" ]]; then
  echo "Error: missing UI files in $UI_SRC" >&2
  exit 1
fi

hooks=$(bash -c 'source <(cat -- /etc/mkinitcpio.conf /etc/mkinitcpio.conf.d/*.conf 2>/dev/null) && echo " ${HOOKS[*]:-} "')
if [[ "$hooks" != *" omarchy-splash "* ]]; then
  echo "Error: omarchy-splash is not active in mkinitcpio HOOKS on this machine." >&2
  echo "OMX-Lukspage overlays omarchy-splash (used on x86/busybox initramfs)." >&2
  exit 1
fi

run_root() {
  if (( EUID == 0 )); then
    "$@"
  else
    sudo "$@"
  fi
}

echo "Installing OMX-Lukspage UI to $UI_DEST..."
run_root install -d -m 0755 "$UI_DEST"
run_root find "$UI_DEST" -mindepth 1 -maxdepth 1 -delete
for f in "$UI_SRC"/*.qml "$UI_SRC"/*.js; do
  [[ -f "$f" ]] || continue
  run_root install -m 0644 "$f" "$UI_DEST/${f##*/}"
done

echo "Installing mkinitcpio hook to $HOOK_DEST..."
run_root install -Dm 0644 "$HOOK_SRC" "$HOOK_DEST"

echo "Installing mkinitcpio drop-in to $DROPIN_DEST..."
run_root install -Dm 0644 "$DROPIN_SRC" "$DROPIN_DEST"

if (( REBUILD )); then
  echo "Rebuilding boot images via omarchy-update-boot-splash..."
  run_root omarchy-update-boot-splash
  echo "Done. OMX-Lukspage will appear on your next boot's LUKS unlock prompt."
else
  echo "Staged OMX-Lukspage (--no-rebuild). Run 'sudo omarchy-update-boot-splash' to rebuild boot images."
fi
