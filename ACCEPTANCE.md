# Acceptance checklist

What to try on a Mac before publishing a version. Tests cover the parts that do not need a Mac; run them with `swift test`.

## Install

- [ ] `bash build.sh` and `bash install.sh` finish without errors. The icon is in the menu bar, and there is no Dock icon.
- [ ] After an update from an older version, only the new one is running and your settings are still there. `ls -a ~/Applications` shows no `.ClipLens-backup` folders.
- [ ] Without Screen Recording access, the shortcut opens a window that explains what is missing. Its button leads to the right page, and ClipLens is in the list there.
- [ ] After you allow access and reopen ClipLens, capturing works.

## Shortcut

Press ⌃⌥⌘T, see the screen dim, press Escape. It has to work every time:

- [ ] twenty times in a row, in a browser, Terminal, Finder, Preview and on the desktop
- [ ] over a full-screen app and in another Space
- [ ] with the pointer on each display
- [ ] after logging in, after sleep and after an hour without using it
- [ ] right after a capture, while the notice is still visible

And then:

- [ ] Note whether it also works while a password field has the focus. macOS reserves the keyboard there.
- [ ] Pressing it twice shows one selection, not two.
- [ ] Dragging works while Control is still held down.
- [ ] The app you were in keeps the focus, both after a capture and after Escape.
- [ ] A new shortcut works at once, still works after a restart, and the old one is free.
- [ ] While recording, Escape keeps the old shortcut. ⌘C and ⇧⌘4 are refused with a reason.
- [ ] If another app holds the shortcut when ClipLens opens, a notice says so after a few seconds. When that app quits, the shortcut works without a restart.

## Capture

- [ ] The selection follows the pointer in all four directions, with border, dimming and size.
- [ ] The copied text matches the selected area on a Retina display, on a non-Retina display and on a display to the left of or below the main one.
- [ ] Text comes out right from a browser, Terminal, a PDF, an image and a remote desktop.
- [ ] A notice such as “Copied 142 characters” appears for about a second, with the right number.
- [ ] Escape, a click, an area without text and a failure all leave the clipboard alone.
- [ ] The first line of the menu shows how long the last capture took. Note it for a small and for a large area.

## Text

- [ ] Original Formatting keeps lines and blank lines. An article with two columns is read column by column. A table pasted into a spreadsheet ends up in cells.
- [ ] Plain Text / Single Paragraph gives one line.
- [ ] Capture Code keeps indentation, quotes, URLs, paths and numbers.
- [ ] Hebrew, and Hebrew mixed with English, comes out in the right order.

## Settings and menu

- [ ] The menu and the notice are readable in light and in dark mode.
- [ ] Every setting is still there after ClipLens was reopened.
- [ ] Launch at Login matches System Settings → General → Login Items, also after changing it there.
- [ ] Test Recognition succeeds and leaves the clipboard alone.
- [ ] About ClipLens names Tsveer LLC and opens the license.
- [ ] Opening ClipLens while it is running shows Settings.

## Privacy

- [ ] Capturing works without a network.
- [ ] No pictures or other new files appear on disk.
- [ ] `log stream --predicate 'subsystem == "com.cliplens.ClipLens"'` shows the steps of a capture, but none of its text.

## Publish

- [ ] The GitHub workflow passes.
- [ ] `bash scripts/release.sh` creates `dist/ClipLens-<version>.zip`.
- [ ] Download that file from the release page with a browser and follow the steps under Install in the README. If Apple has notarized it, there is no warning. Then remove step 3 and the paragraph about it.
- [ ] `bash uninstall.sh` removes the app and its settings.
