#!/bin/bash
# Removes ClipLens, its settings and its Screen Recording access.
#
#   bash uninstall.sh                  from ~/Applications
#   bash uninstall.sh /Applications    from another folder
set -euo pipefail

id="com.cliplens.ClipLens"
folder="${1:-$HOME/Applications}"

if pkill -x -U "$(id -u)" ClipLens; then sleep 1; fi

# This works only while macOS still knows the app, so it comes first.
tccutil reset ScreenCapture "$id" >/dev/null 2>&1 || true
defaults delete "$id" >/dev/null 2>&1 || true

if [[ -d "$folder/ClipLens.app" ]]; then
    rm -rf "$folder/ClipLens.app"
    echo "Removed $folder/ClipLens.app and its settings."
else
    echo "ClipLens is not in $folder. Removed its settings."
fi
