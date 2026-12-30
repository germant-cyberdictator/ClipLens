#!/bin/bash
# Builds ClipLens.app with Apple's command line tools. Run it on a Mac.
#
#   bash build.sh               for this Mac
#   bash build.sh --universal   for Apple Silicon and Intel Macs
#
# The app gets an ad-hoc signature, which is fine on your own Mac. It changes
# with every build, though, and then macOS asks for Screen Recording access
# again. Any certificate avoids that, even a free one from Xcode:
#
#   SIGN_IDENTITY="Apple Development" bash build.sh
set -euo pipefail
cd "$(dirname "$0")"

app="ClipLens.app"
identity="${SIGN_IDENTITY:--}"

fail() { echo "error: $*" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || fail "ClipLens is a Mac app. Run this script on a Mac."
xcrun --find swiftc >/dev/null 2>&1 || fail "Swift is missing. Install it with: xcode-select --install"
sdk="$(xcrun --sdk macosx --show-sdk-version)"
[[ "${sdk%%.*}" -ge 14 ]] || fail "The macOS $sdk SDK is too old. Update Xcode or its command line tools."

case "${1:-}" in
    "") archs=("$(uname -m)") ;;
    --universal) archs=(arm64 x86_64) ;;
    *) fail "Unknown option: $1" ;;
esac

binaries=()
for arch in "${archs[@]}"; do
    echo "Compiling for $arch"
    out=".build/app/$arch"
    rm -rf "$out"
    mkdir -p "$out"
    options=(-O -wmo -swift-version 5 -parse-as-library -target "$arch-apple-macosx14.0")
    xcrun --sdk macosx swiftc "${options[@]}" -module-name ClipLensCore \
        -emit-library -static -o "$out/libClipLensCore.a" \
        -emit-module -emit-module-path "$out/ClipLensCore.swiftmodule" Sources/ClipLensCore/*.swift
    xcrun --sdk macosx swiftc "${options[@]}" -module-name ClipLens -I "$out" -o "$out/ClipLens" \
        Sources/ClipLens/*.swift "$out/libClipLensCore.a"
    binaries+=("$out/ClipLens")
done

echo "Assembling $app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/ClipLens"
cp ClipLens/Info.plist "$app/Contents/Info.plist"
cp ClipLens/ClipLens.icns "$app/Contents/Resources/ClipLens.icns"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
plutil -lint "$app/Contents/Info.plist" >/dev/null

# Signing fails on attributes that Finder and iCloud Drive attach to files.
xattr -cr "$app"
if [[ "$identity" == "-" ]]; then
    codesign --force --sign - "$app"
else
    # Apple only notarizes apps with the hardened runtime and a timestamp.
    codesign --force --options runtime --timestamp --sign "$identity" "$app"
fi
codesign --verify --strict "$app"

version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
echo "Built ClipLens $version for ${archs[*]}. Install it with: bash install.sh"
