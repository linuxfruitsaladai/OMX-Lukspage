#!/bin/bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SRC_DIR/$(basename "${BASH_SOURCE[0]}")"

BUNDLE_DEST="/usr/local/share/omx-lukspage"
HOOK_DEST="/etc/initcpio/install/omx-lukspage"
DROPIN_DEST="/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"

PAYLOAD_FILES=(
  install.sh
  uninstall.sh
  ui/Eye.qml
  ui/Keyboard.qml
  ui/Layouts.qml
  ui/Password.qml
  ui/PixelField.qml
  ui/PixelFieldModel.js
  ui/Splash.qml
  ui/SplashColors.qml
  ui/shell.qml
  hook/omx-lukspage
  hook/zz-omx-lukspage.conf
)

UI_FILES=(
  ui/Eye.qml
  ui/Keyboard.qml
  ui/Layouts.qml
  ui/Password.qml
  ui/PixelField.qml
  ui/PixelFieldModel.js
  ui/Splash.qml
  ui/SplashColors.qml
  ui/shell.qml
)

HOOK_FILES=(
  hook/omx-lukspage
  hook/zz-omx-lukspage.conf
)

REBUILD=1
TRUST_SUMS_SHA256="${OMX_TRUST_SUMS_SHA256:-}"

usage() {
  cat <<'USAGE'
Usage: sudo /run/omx-lukspage-stage/install.sh --trust-sums-sha256 <64-hex-sha256> [--no-rebuild]

Must be executed as root from an independently verified, root-owned,
non-group/world-writable staging directory (see README.md).
USAGE
}

while (($# > 0)); do
  case "$1" in
    --trust-sums-sha256)
      shift
      [[ -n "${1:-}" ]] || { usage >&2; exit 2; }
      TRUST_SUMS_SHA256="$1"
      ;;
    --trust-sums-sha256=*)
      TRUST_SUMS_SHA256="${1#*=}"
      ;;
    --no-rebuild)
      REBUILD=0
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if (( EUID != 0 )); then
  echo "Error: install.sh refuses to self-elevate from a user session." >&2
  echo "Independently verify the release archive and SHA256SUMS first, extract as root into /run/omx-lukspage-stage (0700), and run as root with --trust-sums-sha256 (see README.md)." >&2
  exit 1
fi

if [[ ! "$TRUST_SUMS_SHA256" =~ ^[0-9a-f]{64}$ ]]; then
  echo "Error: --trust-sums-sha256 requires the 64-character lowercase SHA-256 digest of SHA256SUMS." >&2
  exit 1
fi

require_root_owned_path() {
  local path="$1"
  local uid mode
  if [[ -L "$path" || ! -e "$path" ]]; then
    echo "Error: missing or symlinked path: $path" >&2
    exit 1
  fi
  uid="$(stat -c %u "$path")"
  mode="$(stat -c %a "$path")"
  if [[ "$uid" != "0" ]]; then
    echo "Error: refusing to run from non-root-owned path ($path, uid=$uid)." >&2
    echo "Stage and verify the release bundle in a root-owned 0700 directory first (see README.md)." >&2
    exit 1
  fi
  if (( (8#$mode & 8#022) != 0 )); then
    echo "Error: refusing to trust group/world-writable path ($path, mode=$mode)." >&2
    exit 1
  fi
}

require_root_owned_path "$SRC_DIR"
require_root_owned_path "$SRC_DIR/ui"
require_root_owned_path "$SRC_DIR/hook"
require_root_owned_path "$SCRIPT_PATH"
require_root_owned_path "$SRC_DIR/SHA256SUMS"
for rel in "${PAYLOAD_FILES[@]}"; do
  require_root_owned_path "$SRC_DIR/$rel"
done

actual_sums_sha256="$(sha256sum "$SRC_DIR/SHA256SUMS" | awk '{print $1}')"
if [[ "$actual_sums_sha256" != "$TRUST_SUMS_SHA256" ]]; then
  echo "Error: SHA256SUMS digest ($actual_sums_sha256) does not match trusted digest ($TRUST_SUMS_SHA256)." >&2
  exit 1
fi

echo "Verifying all payload files against trusted SHA256SUMS..."
(cd "$SRC_DIR" && sha256sum -c --strict SHA256SUMS)

for rel in "${PAYLOAD_FILES[@]}"; do
  if ! awk -v target="$rel" '$2 == target { found=1; exit } END { exit !found }' "$SRC_DIR/SHA256SUMS"; then
    echo "Error: SHA256SUMS is missing required entry: $rel" >&2
    exit 1
  fi
done

hooks=$(bash -c 'source <(cat -- /etc/mkinitcpio.conf /etc/mkinitcpio.conf.d/*.conf 2>/dev/null) && echo " ${HOOKS[*]:-} "')
if [[ "$hooks" != *" omarchy-splash "* ]]; then
  echo "Error: omarchy-splash is not active in mkinitcpio HOOKS on this machine." >&2
  echo "OMX-Lukspage overlays omarchy-splash (used on x86/busybox initramfs)." >&2
  exit 1
fi

umask 022
BUNDLE_STAGE="$(mktemp -d /usr/local/share/omx-lukspage.stage.XXXXXX)"
cleanup() {
  rm -rf "$BUNDLE_STAGE"
}
trap cleanup EXIT

echo "Installing verified immutable root bundle at $BUNDLE_DEST..."
chown root:root "$BUNDLE_STAGE"
chmod 0755 "$BUNDLE_STAGE"
install -d -m 0755 -o root -g root "$BUNDLE_STAGE/ui" "$BUNDLE_STAGE/hook"

for rel in "${UI_FILES[@]}" "${HOOK_FILES[@]}"; do
  install -m 0444 -o root -g root "$SRC_DIR/$rel" "$BUNDLE_STAGE/$rel"
done
install -m 0544 -o root -g root "$SRC_DIR/uninstall.sh" "$BUNDLE_STAGE/uninstall.sh"
install -m 0444 -o root -g root "$SRC_DIR/SHA256SUMS" "$BUNDLE_STAGE/SHA256SUMS"

# Re-verify the installed UI, hook, and uninstaller inside the immutable bundle stage.
(
  cd "$BUNDLE_STAGE"
  grep -E '  (ui/|hook/|uninstall\.sh$)' SHA256SUMS | sha256sum -c --strict - >/dev/null
)

chmod 0555 "$BUNDLE_STAGE/ui" "$BUNDLE_STAGE/hook" "$BUNDLE_STAGE"

rm -rf "${BUNDLE_DEST}.old"
if [[ -e "$BUNDLE_DEST" ]]; then
  mv -T "$BUNDLE_DEST" "${BUNDLE_DEST}.old"
fi
mv -T "$BUNDLE_STAGE" "$BUNDLE_DEST"
rm -rf "${BUNDLE_DEST}.old"

echo "Installing verified mkinitcpio hook to $HOOK_DEST..."
install -Dm 0644 -o root -g root "$BUNDLE_DEST/hook/omx-lukspage" "$HOOK_DEST"

echo "Installing verified mkinitcpio drop-in to $DROPIN_DEST..."
install -Dm 0644 -o root -g root "$BUNDLE_DEST/hook/zz-omx-lukspage.conf" "$DROPIN_DEST"

if (( REBUILD )); then
  echo "Rebuilding boot images via omarchy-update-boot-splash..."
  omarchy-update-boot-splash
  echo "Done. Verified OMX-Lukspage bundle will appear on your next boot's LUKS unlock prompt."
else
  echo "Staged verified OMX-Lukspage bundle (--no-rebuild). Run 'sudo omarchy-update-boot-splash' to rebuild boot images."
fi
