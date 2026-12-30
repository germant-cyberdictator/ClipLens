#!/bin/bash
# Installs ClipLens.app, replaces an older version and opens it.
#
#   bash install.sh                  into ~/Applications
#   bash install.sh /Applications    into another folder
set -euo pipefail
cd "$(dirname "$0")"

id="com.cliplens.ClipLens"
folder="${1:-$HOME/Applications}"
target="$folder/ClipLens.app"

if [[ ! -d ClipLens.app ]]; then
    echo "error: There is no ClipLens.app here yet. Run this first: bash build.sh" >&2
    exit 1
fi

# macOS recognizes an app by this requirement, which is part of its signature.
requirement() { codesign -d -r- "$1" 2>/dev/null | grep "designated" || true; }

# Copy first and swap at the end. If anything fails, the old version stays.
mkdir -p "$folder"
stage="$(mktemp -d "$folder/.ClipLens-install.XXXXXX")"
finish() {
    if [[ -e "$stage/old.app" && ! -e "$target" ]]; then mv "$stage/old.app" "$target"; fi
    rm -rf "$stage"
}
trap finish EXIT
ditto ClipLens.app "$stage/new.app"
codesign --verify --strict "$stage/new.app"

# Two running versions would compete for the shortcut.
if pkill -x -U "$(id -u)" ClipLens; then
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -x -U "$(id -u)" ClipLens >/dev/null || break
        sleep 0.3
    done
fi

if [[ -e "$target" ]]; then
    # Screen Recording access belongs to one signature. After a change, the
    # switch in System Settings stays on but has no effect, so reset it.
    if [[ "$(requirement "$target")" != "$(requirement "$stage/new.app")" ]]; then
        tccutil reset ScreenCapture "$id" >/dev/null 2>&1 || true
        echo "This build has a new signature. macOS will ask for Screen Recording access again."
    fi
    mv "$target" "$stage/old.app"
fi
mv "$stage/new.app" "$target"

# Up to version 1.0.3 this script kept each version it replaced. macOS could
# open one of those instead of the current one.
for backup in "$folder"/.ClipLens-backup.*; do
    if [[ -d "$backup/ClipLens.app" ]]; then
        rm -rf "$backup"
        echo "Removed an old copy: $backup"
    fi
done

echo "Installed $target"
open "$target" || echo "Open it from $folder."
