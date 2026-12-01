#!/bin/bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v quickshell >/dev/null 2>&1; then
  echo "Error: quickshell is not installed." >&2
  exit 1
fi

# Run with Qt's software backend by default to match initramfs rendering.
export QT_QUICK_BACKEND="${QT_QUICK_BACKEND:-software}"
export OMX_PREVIEW_COLORS="${OMX_PREVIEW_COLORS:-/var/lib/omarchy/login/colors}"

exec quickshell -p "$SRC_DIR/preview.qml"
