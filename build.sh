#!/bin/bash
# Build ClipLens.app locally on macOS 14+ (Apple Silicon or Intel).
# No Homebrew, Xcode project, or third-party dependencies required —
# just the Swift toolchain that ships with Xcode or the standalone
# Swift toolchain.
#
# Usage:
#   bash build.sh            # ad-hoc signed bundle in ./ClipLens.app
#   bash build.sh --clean    # remove build products first
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="ClipLens"
APP_BUNDLE="$APP_NAME.app"
BUILD_DIR=".build"
EXECUTABLE="$BUILD_DIR/$APP_NAME"

if [[ "${1:-}" == "--clean" ]]; then
    rm -rf "$BUILD_DIR" "$APP_BUNDLE"
fi

if ! command -v swiftc >/dev/null 2>&1; then
    echo "error: swiftc not found. Install Xcode or the standalone Swift toolchain." >&2
    exit 1
fi

echo "==> Compiling ClipLensCore (platform-independent logic)"
mkdir -p "$BUILD_DIR"
# Compile the core module first so the app target can link against it.
# On Linux this step also validates the core logic; the AppKit target
# below requires macOS.
swiftc -module-name ClipLensCore -emit-module -emit-library \
    -parse-as-library \
    -o "$BUILD_DIR/libClipLensCore.dylib" \
    Sources/ClipLensCore/*.swift

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "==> Non-macOS host: core module built. The AppKit/Vision app"
    echo "    target requires macOS; skipping bundle assembly."
    echo "    Run this script on a Mac to produce $APP_BUNDLE."
    exit 0
fi

echo "==> Compiling ClipLens app target"
swiftc -module-name ClipLens -emit-executable \
    -I "$BUILD_DIR" -L "$BUILD_DIR" -lClipLensCore \
    -framework AppKit -framework Vision -framework ScreenCaptureKit \
    -framework Carbon -framework ServiceManagement -framework SwiftUI \
    -o "$EXECUTABLE" \
    Sources/ClipLens/*.swift

echo "==> Assembling $APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$EXECUTABLE" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp ClipLens/Info.plist "$APP_BUNDLE/Contents/Info.plist"
if [[ -f ClipLens/ClipLens.icns ]]; then
    cp ClipLens/ClipLens.icns "$APP_BUNDLE/Contents/Resources/$APP_NAME.icns"
fi

echo "==> Ad-hoc signing $APP_BUNDLE"
codesign --force --deep --sign - --identifier "com.cliplens.ClipLens" "$APP_BUNDLE"

echo "==> Verifying signature"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Built $APP_BUNDLE"
