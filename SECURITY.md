# Security policy

## Report a problem

Please report security problems in private, not as a public issue: [open a private report](https://github.com/germant-cyberdictator/ClipLens/security/advisories/new). Only you and the maintainers can read it.

It helps to include the version of ClipLens (**About ClipLens** in the menu), your version of macOS and the steps that show the problem. Please leave out private text and pictures from your screen.

## Supported versions

Only the [latest release](https://github.com/germant-cyberdictator/ClipLens/releases/latest) gets fixes.

## What ClipLens can do on your Mac

- It needs the Screen Recording permission. It takes a picture only after you select an area, and keeps it in memory only until the text is read.
- It puts the recognized text on the clipboard.
- It makes no internet connections, and it needs neither the Accessibility permission nor administrator rights.
- `build.sh`, `install.sh` and `uninstall.sh` use no `sudo` and download nothing.

Apple has not notarized the download. If you would rather not rely on it, [build ClipLens from source](README.md#build-from-source).
