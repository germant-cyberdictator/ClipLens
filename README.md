# ClipLens

A lightweight, free, offline screen-region OCR utility for macOS 14+.

Press **⌃ ⌥ ⌘ T**, drag a rectangle over any text on screen, and the
recognized text lands on your clipboard — then you immediately return
to the app you were in. No screenshot files, no subscriptions, no
Dock icon, no internet, no history, no telemetry.

Inspired by the quick-capture workflow of TextSniper and Shottr, with
an original design.

## Features

- **Menu-bar only** — no Dock icon, no main window. `LSUIElement`
  agent app.
- **Global hotkey** — `Control + Option + Command + T` via Carbon
  `RegisterEventHotKey`, so no Accessibility permission is needed.
  Customizable in Settings.
- **Selection overlay** — crosshair-style dimming outside the
  selection, a refined border, optional dimensions, all drag
  directions, `Escape` to cancel, multiple monitors, Retina scaling,
  and negative display coordinates.
- **On-demand capture** — ScreenCaptureKit, one frame per capture,
  images kept only in memory and released promptly. Nothing is ever
  written to disk and images never touch the clipboard.
- **Accurate on-device OCR** — Vision `VNRecognizeTextRequest` in
  accurate mode. Automatic language detection with English and
  Hebrew prioritized; mixed and right-to-left text handled by
  bounding-box reading order.
- **Three output modes** — Original Formatting, Plain Text / Single
  Paragraph, and Code and Terminal (language correction disabled,
  indentation reconstructed from bounding boxes, punctuation,
  paths, URLs and numbers preserved verbatim).
- **Clipboard-safe** — only successfully recognized, non-empty plain
  text is copied. Cancellation, empty selections and failures leave
  the previous clipboard untouched.
- **Quiet confirmation** — a small pill ("Copied 142 characters")
  for about one second, then you're back in your previous app.
- **Privacy by design** — no accounts, uploads, external APIs,
  history, or text logging. Screen Recording permission is requested
  only when you first capture, with an explanation and a button to
  System Settings.

## Build & install (Mac)

Requirements: macOS 14+, Apple Silicon or Intel, the Swift toolchain
(Xcode or the standalone Swift toolchain). No Homebrew, Python
packages, Electron, Node.js, or third-party dependencies.

```sh
cd ClipLens
bash build.sh
bash install.sh
```

That produces an ad-hoc signed `ClipLens.app` (no paid developer
account needed) and installs it to `~/Applications`. Launch it from
Finder, Spotlight, or `open ~/Applications/ClipLens.app`.

To remove it:

```sh
bash uninstall.sh
```

## How it works

```
hotkey / menu → Screen Recording check → selection overlay
  → ScreenCaptureKit (one frame) → Retina-aware crop
  → Vision OCR (accurate, off main thread)
  → format (original / paragraph / code)
  → NSPasteboard → confirmation pill → previous app
```

The platform-independent logic — formatting, reading order,
indentation reconstruction, display geometry, settings persistence,
and language filtering — lives in `ClipLensCore` and is unit-tested
with `swift test`:

```sh
swift test
```

## Project layout

```
ClipLens/
├── Package.swift                    SwiftPM manifest (core + tests)
├── build.sh                         Builds and ad-hoc signs ClipLens.app
├── install.sh / uninstall.sh        ~/Applications install/remove
├── ClipLens/                        Bundle resources
│   ├── Info.plist
│   └── ClipLens.entitlements
├── Sources/
│   ├── ClipLensCore/                Platform-independent logic
│   │   ├── Models.swift             Output modes, geometry types
│   │   ├── Languages.swift          Vision language table
│   │   ├── Settings.swift           Preferences + UserDefaults store
│   │   ├── TextFormatter.swift      Reading order + output modes
│   │   └── CaptureGeometry.swift    Selection → pixel crop mapping
│   └── ClipLens/                    macOS app (AppKit / Vision / SCKit)
│       ├── ClipLensApp.swift        Entry point, menu-bar agent
│       ├── AppCoordinator.swift     Capture cycle orchestration
│       ├── MenuBarController.swift  Status item + menu
│       ├── HotKeyManager.swift      Carbon RegisterEventHotKey
│       ├── SelectionOverlay.swift   Drag overlay + dimming
│       ├── CaptureService.swift     ScreenCaptureKit capture
│       ├── OCRService.swift         OCREngine protocol + Vision engine
│       ├── ClipboardService.swift   Pasteboard writes
│       ├── FeedbackService.swift    Confirmation pill
│       ├── PermissionService.swift  Screen Recording TCC handling
│       ├── LaunchAtLoginService.swift  SMAppService
│       └── SettingsWindow.swift     SwiftUI settings
├── Tests/ClipLensCoreTests/         Unit tests for the core logic
├── scripts/generate_icon.py         Original icon generator
├── ACCEPTANCE.md                    Manual acceptance checklist
└── AGENTS.md                        Build assignment
```

## Known limitations

- **Compilation verified only on macOS.** This repository was authored
  and reviewed on Linux, where the AppKit/Vision/ScreenCaptureKit
  layers cannot be compiled. `ClipLensCore` is platform-independent
  and is covered by unit tests; run `swift test` and `bash build.sh`
  on a Mac before relying on the app.
- **Shortcut customization** is stored and re-registered, but the
  Settings UI currently offers a reset to the default combination
  rather than live key capture. The default `⌃ ⌥ ⌘ T` is registered
  at launch.
- **Vision language availability** depends on the installed macOS
  revision; ClipLens only offers languages Vision reports as
  supported and falls back gracefully when a selection has no text.
- **Secure Input / protected screens** (e.g. password fields,
  some DRM content) cannot be captured by macOS — ClipLens will
  report a failure and leave the clipboard untouched.
- **Two-column layouts** are ordered by bounding-box Y then X, which
  is correct for ordinary documents but may interleave columns in
  exotic layouts.
- Ad-hoc signing means Gatekeeper may warn on first launch from a
  downloaded copy; right-click → Open, or install from this repo
  directly, avoids it.

## Privacy

ClipLens processes everything locally. Screen images exist only in
memory for the duration of a capture. Recognized text is written to
your clipboard and nowhere else. There are no analytics, no network
calls, and no stored history.
