#!/bin/bash
# Makes the file to publish: dist/ClipLens-<version>.zip
#
# Other people's Macs only open ClipLens without a warning after Apple has
# checked it. That takes a paid Apple Developer account and one-time setup:
#
#   xcrun notarytool store-credentials cliplens
#
# After that:
#
#   SIGN_IDENTITY="Developer ID Application" NOTARY_PROFILE=cliplens bash scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if ! bash build.sh --universal; then
    echo "That failed. Trying again without support for Intel Macs."
    bash build.sh
fi
version="$(plutil -extract CFBundleShortVersionString raw ClipLens.app/Contents/Info.plist)"
archive="dist/ClipLens-$version.zip"
mkdir -p dist

# Without --norsrc, attributes that macOS attaches to files can end up as extra
# files in the zip, and some unpacking tools leave them inside the app.
pack() {
    rm -f "$archive"
    ditto -c -k --norsrc --keepParent ClipLens.app "$archive"
}
pack

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$archive" --keychain-profile "$NOTARY_PROFILE" --wait
    # Attach Apple's approval, so that it also counts without a network.
    xcrun stapler staple ClipLens.app
    pack
else
    echo "Not notarized: macOS will block this app on other Macs until the user allows it."
fi

# Unpack it once, the way other people will, and check the signature.
check="$(mktemp -d)"
trap 'rm -rf "$check"' EXIT
ditto -x -k "$archive" "$check"
codesign --verify --strict "$check/ClipLens.app"

echo "Ready to publish, for $(xcrun lipo -archs "$check/ClipLens.app/Contents/MacOS/ClipLens"):"
shasum -a 256 "$archive"
