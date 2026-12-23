# ClipLens

**Created by Tsveer LLC** · macOS 14+ · [MIT License](LICENSE)

Copy text from a screen region on macOS 14 or later. ClipLens lives in the menu bar and uses Apple Vision locally. It needs no account, model download or network connection.

## Capture text

1. Open ClipLens and select **Capture Text** from the menu bar or press **Control + Option + Command + T**.
2. Allow Screen Recording when macOS asks. If necessary, reopen ClipLens after granting access.
3. Drag around the text on one display and release. Press Escape to cancel.
4. Paste with **Command + V**. Check OCR output before running any command.

Use **Change Shortcut…** in the menu bar or **Settings → Global Shortcut** to change the key combination. Include Control, Option or Command. If registration fails, quit other copies of ClipLens or try another combination. The current shortcut stays active if a replacement fails.

**Capture Code** disables language correction and estimates indentation. **Original Formatting** keeps line breaks. **Plain Text** joins lines into one paragraph. Recognition accuracy varies with the font, language, layout and display scale. Check punctuation, columns and mixed right-to-left text carefully.

## Build from source

Use an Apple Silicon Mac with the Xcode command line tools. The build uses Swift and native macOS frameworks.

```sh
bash build.sh
bash install.sh
open "$HOME/Applications/ClipLens.app"
```

For a local build, the app is ad-hoc signed. It is not notarized. Run the core tests with `swift test` on a Mac with Xcode and XCTest. See [the manual checklist](ACCEPTANCE.md) for live checks. To uninstall, quit the app and run `bash uninstall.sh` to remove the installed app and preferences.

## Troubleshooting

- Look at the top line in the menu for the last result.
- **Test OCR…** reads an in-memory English sample without capturing your screen or changing the clipboard.
- For capture permission, check System Settings → Privacy & Security → Screen & System Audio Recording. Protected content may be blank.
- Keep only one copy of ClipLens running. Some shortcuts are reserved by macOS or other apps.

## Privacy

After you select a region, ClipLens requests a single frame of that display from ScreenCaptureKit. It crops the frame in memory and sends the selected pixels to Apple Vision on the Mac. ClipLens saves preferences, but no screenshots or OCR history. Recognized text is copied to the system clipboard. Clipboard managers and Universal Clipboard may handle it according to your settings.

## Credits and license

ClipLens is a project of Tsveer LLC. Tsveer LLC directed the design, selected the workflow and tested the app on macOS. The initial Swift implementation and first revision were generated with Glimmer running locally through OpenCode. OpenAI Codex assisted with code review, Mac integration and packaging. Neither model is required to run ClipLens.

Copyright © 2026 Tsveer LLC. Released under the [MIT License](LICENSE). Keep the copyright and permission notice with copies or substantial portions of the software.
