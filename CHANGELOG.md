# Changelog

## 1.1.0

### Shortcut

- Every press brings up the selection, even while the last text is still being read. Those presses used to be ignored.
- The selection no longer depends on macOS making ClipLens the active app, which macOS may refuse. It covers all displays and full-screen apps, and a crosshair shows that it is there.
- When another app holds the shortcut, ClipLens says so and takes over as soon as it is free.
- A capture that hangs is given up instead of blocking every later one.
- Only one copy of ClipLens runs at a time. The one opened last stays.
- Holding Control a little longer no longer cancels the selection.
- Capture Code can have its own shortcut. Shortcuts that apps or macOS need themselves, such as ⌘C, are refused with a reason.

### Speed

- ClipLens asks macOS for the selected area only, not for the whole display. For an area of 600 × 200 points on a 14-inch MacBook Pro, that is 12 times fewer pixels.
- Everything that can be prepared happens while you are still dragging.
- Opening the menu no longer waits for Vision.
- The first line of the menu shows how long the last capture took.

### Text

- Text in several columns is read column by column. Tables keep their rows, with tabs between the cells.
- Code keeps its indentation, aligned columns and blank lines.
- Small text in a tall selection is no longer skipped. Small selections are prepared so that Vision reads them better.
- The language menu lists everything that the installed version of macOS supports.

### Fixed

- A selection dragged past the edge of a display captured too much.
- A damaged setting could crash ClipLens when it opened.
- Launch at Login shows what macOS really does, and no longer turns itself on again.
- Notices are readable in light mode, stay clear of the Dock and also show over full-screen apps.

### Installing

- `install.sh` quits the running version, replaces it and opens the new one. If anything fails, the old version stays. It also removes the backups that earlier versions left behind.
- `build.sh` can sign with a certificate and build for Intel Macs.
- `scripts/release.sh` creates the file to publish.
- ClipLens has a new icon.

For earlier versions, see the commit history.
