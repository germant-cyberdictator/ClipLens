# ClipLens

**Created by Tsveer LLC** · macOS 14+ · [MIT License](LICENSE)

Copy text from anything on your Mac's screen: images, videos, PDFs, error messages, remote desktops. Press a shortcut, drag around the text and paste.

![Animation: a code on a slide in a video call is selected with ClipLens and pasted into a note.](docs/demo.gif)

ClipLens lives in the menu bar and reads text with Apple Vision on your Mac. It needs no account, no model download and no internet connection.

## Install

1. Download the zip from the [latest release](../../releases/latest) and open it.
2. Move ClipLens to your Applications folder. Do this before you open it for the first time.
3. Open it. macOS will say that it could not verify ClipLens. Click **Done**, go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. [Apple describes this step here.](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac)

The warning appears because Apple has not notarized the download, which takes a paid developer account. You can also [build ClipLens yourself](#build-from-source) with two commands, and then there is no warning.

To update, quit ClipLens and replace it with the new version. macOS then asks for Screen Recording access again. If it does not, see [Troubleshooting](#troubleshooting).

## Capture text

1. Press **Control + Option + Command + T** (⌃⌥⌘T). The screen dims.
2. Drag around the text on one display and let go. To cancel, press Escape or just click.
3. Paste with **Command + V**.

The first time, macOS asks for Screen Recording access. Every app that reads the screen needs it, even for a single picture. Turn on ClipLens in System Settings, then reopen it.

Recognition is not perfect. Check commands before you run them, and look closely at punctuation and at text that mixes right-to-left and left-to-right languages.

### Output modes

| Mode | Result |
| --- | --- |
| Original Formatting | Lines as shown, with blank lines and table rows. Columns of running text are read one after the other. |
| Plain Text / Single Paragraph | Everything joined into one line. |
| Code and Terminal | Indentation and aligned columns are kept. No autocorrection, straight quotes. |

**Capture Code** in the menu always uses the last one, whatever is chosen under Output Mode.

### Shortcuts

**Change Shortcut…** in the menu records a new shortcut. In Settings you can also give Capture Code one of its own.

## Build from source

You need macOS 14 or later and Apple's command line tools. If they are missing, run `xcode-select --install`. Then open Terminal in the folder with the source code:

```sh
bash build.sh
bash install.sh
```

This puts ClipLens into `~/Applications` and opens it. Use `bash install.sh /Applications` for another folder. Update the same way: get the new source code and run both commands again.

The signature of a local build changes with every update, and then macOS asks for Screen Recording access again. Signing with a certificate avoids that, even with a free one from Xcode:

```sh
SIGN_IDENTITY="Apple Development" bash build.sh
```

`bash uninstall.sh` removes the app, its settings and its access.

ClipLens is made for Apple Silicon. `bash build.sh --universal` also builds for Intel Macs. The automatic tests pass on an Intel Mac, but nobody has used the app on one yet.

## Troubleshooting

**The shortcut does nothing.** Open the menu. If macOS refused the shortcut, a warning at the top says why. Usually another app uses it, and **Change Shortcut…** lets you pick a different one. Without a warning, watch the log while you press the shortcut:

```sh
log stream --predicate 'subsystem == "com.cliplens.ClipLens"'
```

Each press that reaches ClipLens appears as `Requested: captureText`. The log never contains text from your screen, so you can include it when you report a problem.

**macOS says that access is missing, but ClipLens is turned on in System Settings.** The entry belongs to an older version. Remove it and open ClipLens again:

```sh
tccutil reset ScreenCapture com.cliplens.ClipLens
```

If macOS does not ask for access after that, restart the Mac.

**macOS asks for access again after some time.** From macOS 15 on, this is normal for apps that read the screen. Allow it to go on using ClipLens.

**Nothing is recognized.** **Test Recognition** in Settings reads a built-in sample. If that works, the app you captured may protect its content, as some video players do. Protected content comes out blank.

**The icon is missing from the menu bar.** macOS hides icons when the menu bar is full. Open ClipLens again to get to its Settings.

## Privacy

After you select an area, ClipLens asks macOS for one picture of it. If that fails, it takes one picture of that display and cuts out the area. Pictures exist only in memory and only until the text is read. ClipLens stores its settings, but no pictures and no history, and it never connects to the internet.

The text goes on the clipboard. Clipboard managers and Universal Clipboard may pass it on, depending on your settings.

## Development

- `Sources/ClipLensCore` holds everything that does not need a Mac: text layout, geometry, settings and the steps of a capture. `swift test` tests it on Linux, and on a Mac with Xcode.
- `Sources/ClipLens` is the app around it. [ACCEPTANCE.md](ACCEPTANCE.md) lists what to try by hand on a Mac.
- `python3 scripts/generate_icon.py` draws the app icon.

To publish a version, change the version numbers in `ClipLens/Info.plist`, describe it in [CHANGELOG.md](CHANGELOG.md) and run:

```sh
bash scripts/release.sh
```

This creates `dist/ClipLens-<version>.zip`. The comments in the script explain how to have Apple notarize it, which takes a paid Apple Developer account.

## Credits and license

ClipLens is a project of Tsveer LLC. Tsveer LLC directed the design, selected the workflow and tested the app on macOS. The initial Swift implementation and first revision were generated with Glimmer running locally through OpenCode. OpenAI Codex assisted with code review, Mac integration and packaging. Version 1.1 was reworked with Claude Code. None of them is needed to run ClipLens.

Copyright © 2026 Tsveer LLC. Released under the [MIT License](LICENSE). Keep the copyright and permission notice with copies or substantial portions of the software.
