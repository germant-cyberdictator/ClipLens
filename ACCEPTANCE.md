# ClipLens — Manual Acceptance Checklist

Run on a Mac (Apple Silicon, macOS 14+) after `bash build.sh &&
bash install.sh`. Items marked **[Mac-only]** cannot be verified on
Linux and were not compiled/tested during development on Linux.

## Build & install

- [ ] **[Mac-only]** `bash build.sh` completes and produces `ClipLens.app`.
- [ ] **[Mac-only]** `codesign --verify --deep --strict ClipLens.app` passes.
- [ ] **[Mac-only]** `bash install.sh` installs to `~/Applications/ClipLens.app`.
- [ ] **[Mac-only]** Launching shows a menu-bar icon and no Dock icon.
- [ ] `swift test` passes (core logic; requires XCTest).

- [ ] About ClipLens shows Tsveer LLC and opens the included MIT license.

## Hotkey & menu

- [ ] Launch only one copy. Change the shortcut from the menu and use it while another app has focus.
- [ ] Cancel recording with Escape. Confirm the saved shortcut is unchanged after relaunch.
- [ ] Choose a shortcut registered exclusively elsewhere. Confirm a warning appears and the old shortcut still works.
- [ ] Reset in Settings, relaunch and verify the original shortcut.
- [ ] Test OCR reads the sample without updating the clipboard.

- [ ] **[Mac-only]** `⌃ ⌥ ⌘ T` opens the selection overlay.
- [ ] Menu shows Capture Text, Capture Code, Recognition Language,
      Output Mode, Launch at Login, Settings…, About ClipLens, Quit.
- [ ] Menu bar icon uses a system SF Symbol and adapts to light/dark mode.
- [ ] Settings window opens; language, output mode, dimensions,
      launch-at-login toggles persist after relaunch.
- [ ] Launch at Login registers via System Settings → General → Login Items.

## Capture & OCR

- [ ] Drag in all four directions; border, dimming, and dimensions follow.
- [ ] `Escape` cancels; clipboard unchanged; focus returns to previous app.
- [ ] Drag on a second monitor (including a left/negative-origin display).
- [ ] Retina display: selection maps to correct pixels (no offset).
- [ ] Capture text from a browser, terminal, PDF, and image viewer.
- [ ] "Copied N characters" pill appears for ~1 second with the right count.
- [ ] Previous clipboard is preserved when the selection has no text.
- [ ] Overlapping captures are ignored (second hotkey press during OCR).
- [ ] Code mode preserves indentation, `https://` URLs, file paths, numbers.
- [ ] Paragraph mode collapses to a single line.
- [ ] Check Hebrew and mixed-script text where Vision supports it. Record recognition or ordering issues.
- [ ] Unsupported language selection degrades gracefully (no crash, no clipboard change).

## Privacy & permissions

- [ ] First capture prompts for Screen Recording with an explanation;
      Settings button opens the correct System Settings page.
- [ ] No screenshot files appear anywhere on disk after use.
- [ ] No Dock icon, no main window, no history or log files created.
- [ ] App works fully offline (disable Wi-Fi and repeat a capture).

## Uninstall

- [ ] `bash uninstall.sh` removes `~/Applications/ClipLens.app` and preferences.
