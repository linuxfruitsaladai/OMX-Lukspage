#!/bin/bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SRC_DIR/$(basename "${BASH_SOURCE[0]}")"

BUNDLE_DEST="/usr/local/share/omx-lukspage"
HOOK_DEST="/etc/initcpio/install/omx-lukspage"
DROPIN_DEST="/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"

# Explicit allowlist of boot-critical files and their reviewed SHA-256 digests.
read -r -d '' PINNED_SHA256SUMS <<'EOF' || true
0dac00e9cce807f619911d2a593b42832a4ccc3d5c2369e2c5486a630eeb2da8  ui/Eye.qml
d4aebedacae42f2b9349ae2f7523d6beba713bbcc7a2abcb7e0a8e2d41ad2924  ui/Keyboard.qml
f9eb9e6672eaef5cfbbb57c8059b488726dc47562144d0083fa64f4ae3473f90  ui/Layouts.qml
6a2f3493f35d4f31635356f18e56c30f297b28fcf6b8566313a56c3479c90e2c  ui/Password.qml
8e16e8131ecd759da3c73c5f44878a2131783a61a38c299f368128d6e98e9542  ui/PixelField.qml
220c0095af3732154b07661181453dc2461b698fc0152813678f6638e7caaa4c  ui/PixelFieldModel.js
c8b58fc21571165d612e6fe81920f8a1605ba924771f1f13e407c1e981b7eeb3  ui/Splash.qml
e29ddca7676eb89f4eec978f547cbcf05d7001a8c36f268c2b22abd92df8b3b8  ui/SplashColors.qml
cc8122e4411da044d42834a8c5b548b56183c2d96e7f1ad670a028f37b206406  ui/shell.qml
f7b663212aba5231d9cfb81891e362adbcfa1777ae3c1319e0c8485b61bfcfbc  hook/omx-lukspage
1af7cc0f4156ade2619f76ac9d1b08ea7d400488b00f051d1275c947ff0c6bca  hook/zz-omx-lukspage.conf
EOF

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

hooks=$(bash -c 'source <(cat -- /etc/mkinitcpio.conf /etc/mkinitcpio.conf.d/*.conf 2>/dev/null) && echo " ${HOOKS[*]:-} "')
if [[ "$hooks" != *" omarchy-splash "* ]]; then
  echo "Error: omarchy-splash is not active in mkinitcpio HOOKS on this machine." >&2
  echo "OMX-Lukspage overlays omarchy-splash (used on x86/busybox initramfs)." >&2
  exit 1
fi

if (( EUID != 0 )); then
  if (( AS_ROOT )); then
    echo "Error: privilege escalation failed." >&2
    exit 1
  fi
  args=(--as-root)
  (( REBUILD == 0 )) && args+=(--no-rebuild)
  exec sudo -- /bin/bash "$SCRIPT_PATH" "${args[@]}"
fi

umask 022

STAGE_DIR="$(mktemp -d /run/omx-lukspage-stage.XXXXXX)"
BUNDLE_STAGE="$(mktemp -d /usr/local/share/omx-lukspage.stage.XXXXXX)"
cleanup() {
  rm -rf "$STAGE_DIR" "$BUNDLE_STAGE"
}
trap cleanup EXIT
chmod 0700 "$STAGE_DIR"

# Copy only explicit allowlisted non-symlink regular files into the root-only stage
# before verifying checksums, preventing TOCTOU swaps from a user-writable checkout.
stage_file() {
  local rel="$1"
  local src="$SRC_DIR/$rel"
  if [[ -L "$src" || ! -f "$src" ]]; then
    echo "Error: missing or symlinked payload file: $src" >&2
    exit 1
  fi
  install -Dm 0600 "$src" "$STAGE_DIR/$rel"
}

for rel in "${UI_FILES[@]}" "${HOOK_FILES[@]}" "SHA256SUMS"; do
  stage_file "$rel"
done

if ! cmp -s "$STAGE_DIR/SHA256SUMS" <(printf '%s\n' "$PINNED_SHA256SUMS"); then
  echo "Error: repository SHA256SUMS does not match the reviewed pinned manifest." >&2
  exit 1
fi

echo "Verifying staged bundle integrity inside root stage..."
(cd "$STAGE_DIR" && sha256sum -c --strict - <<<"$PINNED_SHA256SUMS")

echo "Staging verified immutable root bundle at $BUNDLE_DEST..."
chown root:root "$BUNDLE_STAGE"
chmod 0755 "$BUNDLE_STAGE"
install -d -m 0755 -o root -g root "$BUNDLE_STAGE/ui" "$BUNDLE_STAGE/hook"

for rel in "${UI_FILES[@]}" "${HOOK_FILES[@]}"; do
  install -m 0444 -o root -g root "$STAGE_DIR/$rel" "$BUNDLE_STAGE/$rel"
done
install -m 0444 -o root -g root "$STAGE_DIR/SHA256SUMS" "$BUNDLE_STAGE/SHA256SUMS"

(cd "$BUNDLE_STAGE" && sha256sum -c --strict SHA256SUMS >/dev/null)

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
