#!/bin/bash
# Install ClipLens.app into ~/Applications (default) or a custom
# destination. Re-signs ad-hoc so Gatekeeper sees a fresh bundle.
#
# Usage:
#   bash install.sh                  # -> ~/Applications/ClipLens.app
#   bash install.sh /path/to/Apps    # custom destination directory
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="ClipLens"
DEST_DIR="${1:-$HOME/Applications}"
DEST="$DEST_DIR/$APP_NAME.app"

if [[ ! -d "$APP_NAME.app" ]]; then
    echo "error: $APP_NAME.app not found. Run 'bash build.sh' first." >&2
    exit 1
fi

mkdir -p "$DEST_DIR"
codesign --verify --deep --strict "$APP_NAME.app"
if [[ -e "$DEST" || -L "$DEST" ]]; then
    BACKUP=$(mktemp -d "$DEST_DIR/.ClipLens-backup.XXXXXX")
    mv "$DEST" "$BACKUP/ClipLens.app"
    echo "Previous copy saved in $BACKUP"
fi
cp -R "$APP_NAME.app" "$DEST"

# Re-sign after copying so the signature covers the installed copy.
codesign --force --deep --sign - --identifier "com.cliplens.ClipLens" "$DEST"
codesign --verify --deep --strict "$DEST"

echo "==> Dynamic dependencies (should be Apple frameworks / system only)"
otool -L "$DEST/Contents/MacOS/$APP_NAME" || true

echo "Installed $DEST"
echo "Launch it from $DEST_DIR, or run: open \"$DEST\""
