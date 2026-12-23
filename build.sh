#!/bin/bash
# Build ClipLens.app locally on macOS 14+ (Apple Silicon or Intel).
# Uses a native release build so ClipLensCore is linked statically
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
PRODUCT="$BUILD_DIR/native/$APP_NAME"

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

echo "==> Building for macOS 14+"
mkdir -p "$BUILD_DIR/native"
target="$(uname -m)-apple-macosx14.0"
swiftc -O -target "$target" -module-name ClipLensCore -parse-as-library -emit-module -emit-module-path "$BUILD_DIR/native/ClipLensCore.swiftmodule" -emit-library -static -o "$BUILD_DIR/native/libClipLensCore.a" Sources/ClipLensCore/*.swift
swiftc -O -target "$target" -module-name ClipLens -I "$BUILD_DIR/native" Sources/ClipLens/*.swift "$BUILD_DIR/native/libClipLensCore.a" -o "$PRODUCT"

echo "==> Assembling $APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$PRODUCT" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp LICENSE "$APP_BUNDLE/Contents/Resources/LICENSE.txt"
cp ClipLens/Info.plist "$APP_BUNDLE/Contents/Info.plist"

if [[ -d ClipLens.iconset ]]; then
    echo "==> Compiling iconset into ClipLens.icns"
    swift scripts/pack-icon.swift "$APP_BUNDLE/Contents/Resources/$APP_NAME.icns"
fi

echo "==> Ad-hoc signing $APP_BUNDLE"
codesign --force --deep --sign - --identifier "com.cliplens.ClipLens" "$APP_BUNDLE"

echo "==> Verifying signature"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Dynamic dependencies (should be Apple frameworks / system only)"
otool -L "$APP_BUNDLE/Contents/MacOS/$APP_NAME" || true

echo "Built $APP_BUNDLE"
