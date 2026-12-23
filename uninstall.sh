#!/bin/bash
# Remove the installed ClipLens.app and its preferences.
#
# Usage:
#   bash uninstall.sh                  # remove from ~/Applications
#   bash uninstall.sh /path/to/Apps    # custom destination directory
set -euo pipefail

DEST_DIR="${1:-$HOME/Applications}"
DEST="$DEST_DIR/ClipLens.app"

if [[ -d "$DEST" ]]; then
    rm -rf "$DEST"
    echo "Removed $DEST"
else
    echo "ClipLens.app not found at $DEST (nothing to remove)."
fi

# Remove persisted preferences (settings only — ClipLens stores no
# recognized text, history, or screenshots anywhere).
defaults delete com.cliplens.ClipLens 2>/dev/null || true
echo "Removed ClipLens preferences."
