#!/bin/bash
# Build ClipLens.app locally on macOS 14+ (Apple Silicon or Intel).
# Uses a SwiftPM release build so ClipLensCore is linked statically
# into the executable — no dylib to copy or sign separately.
#
# Usage:
#   bash build.sh            # ad-hoc signed bundle in ./ClipLens.app
#   bash build.sh --clean    # remove build products first
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="ClipLens"
APP_BUNDLE="$APP_NAME.app"
BUILD_DIR=".build"
PRODUCT="$BUILD_DIR/release/$APP_NAME"

if [[ "${1:-}" == "--clean" ]]; then
    rm -rf "$BUILD_DIR" "$APP_BUNDLE"
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "error: ClipLens is a macOS app. Run this script on a Mac." >&2
    exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
    echo "error: swift not found. Install Xcode or the standalone Swift toolchain." >&2
    exit 1
fi

echo "==> Building release executable with SwiftPM (macOS 14 target)"
# Native architecture only (arm64 on Apple Silicon); a universal
# binary would need a separate fat-binary step SwiftPM does not
# provide for executables.
swift build -c release \
    --target ClipLens \
    -Xswiftc -target -Xswiftc "$(uname -m)-apple-macos14.0"

echo "==> Assembling $APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$PRODUCT" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp ClipLens/Info.plist "$APP_BUNDLE/Contents/Info.plist"

if [[ -d ClipLens.iconset ]]; then
    echo "==> Compiling iconset into ClipLens.icns"
    iconutil -c icns ClipLens.iconset -o "$APP_BUNDLE/Contents/Resources/$APP_NAME.icns"
fi

echo "==> Ad-hoc signing $APP_BUNDLE"
codesign --force --deep --sign - --identifier "com.cliplens.ClipLens" "$APP_BUNDLE"

echo "==> Verifying signature"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Dynamic dependencies (should be Apple frameworks / system only)"
otool -L "$APP_BUNDLE/Contents/MacOS/$APP_NAME" || true

echo "Built $APP_BUNDLE"
