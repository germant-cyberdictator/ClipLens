# ClipLens

When the user says **Build ClipLens** (case insensitive), execute the following assignment now in one autonomous development session. For other requests, follow the user's current task. Do not start a build simply because you read this file. The older Prompt.txt, generate.sh and request.py are a separate single-file experiment. Skip those instructions and do not run that generator.

## Assignment

Act as a senior native macOS application engineer. Build a complete, functional, lightweight, free offline screen-region OCR utility in Swift for macOS 14+ on an Apple Silicon M1 MacBook Pro with 16 GB RAM. Take inspiration from the quick capture workflow of TextSniper and Shottr. Use an original design.

The user presses a global shortcut, drags a rectangle, gets recognized text on the clipboard and immediately returns to the previous app. No screenshot files, subscriptions, unnecessary windows or internet connection.

## Capture and interface

- Use AppKit and SwiftUI where appropriate. Menu bar only, no Dock icon. Register a customizable global Control + Option + Command + T shortcut. Prefer Carbon RegisterEventHotKey to avoid Accessibility permission.
- Provide Capture Text, Capture Code, Recognition Language, Output Mode, Launch at Login, Settings, About ClipLens and Quit. Use SF Symbols, system typography, native materials and automatic dark and light appearance.
- Display a crosshair, subtle dimming outside the selected area and a clear refined selection border. Allow all drag directions, optional dimensions and Escape to cancel. Keep interaction smooth without unnecessary animation.
- Handle multiple monitors, different scale factors, Retina pixels and negative display coordinates. Support browsers, terminals, PDFs, images, remote desktops and other apps wherever macOS allows capture.
- Capture on demand with ScreenCaptureKit. Avoid persistent recording. Keep images exclusively in memory, release them promptly, never save screenshots even temporarily and never put images on the clipboard.
- Process OCR asynchronously, keep UI work on the main thread, prevent overlapping captures, minimize idle CPU, release observers, event handlers and resources correctly.
- Copy only successfully recognized nonempty plain text. Preserve the previous clipboard on cancellation, empty selection and failure. Show a quiet confirmation with the actual character count, for example “Copied 142 characters”, for about one second. Preserve the previous app's focus.

## Recognition and privacy

- Use Vision VNRecognizeTextRequest in accurate mode. Automatically detect supported languages where available. Prioritize English and Hebrew where supported by the installed Vision revision. Handle mixed languages and right-to-left text carefully. Gracefully handle unsupported languages.
- Provide Original Formatting, Plain Text / Single Paragraph, and Code and Terminal output modes.
- Code mode disables language correction. Use bounding boxes to reconstruct reading order and indentation where possible. Preserve punctuation, capitalization, special characters, line breaks, shell commands, file paths, URLs and numbers. Avoid smart quotes. Never execute recognized commands.
- Request Screen Recording permission only when needed. Explain why and offer a button to open the appropriate System Settings page. No administrator privileges, telemetry, analytics, history, text logging, uploads, external APIs or cloud services.
- Separate application lifecycle, menu bar, shortcuts, capture, selection overlay, OCR, formatting, clipboard, settings, permissions and feedback. Provide a lightweight OCR protocol for a potential future local Hugging Face engine. Do not download or integrate additional models.

## Delivery

Create all files directly in this repository. Include complete Swift sources, Package.swift if applicable or another reliable native build, Info.plist, required entitlements if applicable, a simple original app icon, build.sh, install.sh, uninstall.sh, README.md, .gitignore, unit tests for platform-independent formatting logic and a manual acceptance checklist. Adapt existing scaffold files as needed.

After cloning on the Mac, the user should be able to run:

    cd ClipLens
    bash build.sh
    bash install.sh

Build a valid ClipLens.app bundle and ad-hoc sign it locally without a paid developer account. Default to ~/Applications. Use standard Apple frameworks and developer tools. Require no Homebrew, Python packages, Electron, Node.js or third-party runtime dependencies.

## Execution and boundaries

- Inspect the current working directory first. Work exclusively inside the ClipLens Git repository. Do not access parent directories, unrelated repositories, credentials or private files. Leave the harness, model configuration, inference services and other projects alone.
- Preserve existing OpenCode configuration. Ignore opencode.json, opencode.jsonc and .opencode/ in Git. Never commit inference configuration, credentials, secrets or build products. Use no network services or external AI providers.
- Plan, implement, inspect and correct autonomously using available tools. Deliver actual files. Do not stop after planning, respond only with snippets or ask routine implementation questions. Prefer reliable working software over complexity.
- Review the entire project for consistency. Check Swift compiler compatibility, API availability, AppKit lifecycle, concurrency, actor isolation, main-thread UI work, display transforms, Retina scaling, memory management, global shortcuts, bundle layout and shell correctness. Do not invent Apple APIs.
- Run every meaningful available local validation. The development host is Linux. Explicitly document Mac-only verification that remains. Never claim compilation or testing you did not perform.
- Finish with a separate self-review. Resolve placeholders, pseudocode and unfinished core features. If local commits are permitted, inspect the staged diff and commit only relevant source, assets, scripts, tests, ignore rules and documentation. Preserve unrelated work. Use the commit message “feat: initial ClipLens native macOS offline OCR application”. Do not push, create remote repositories or modify Git credentials.
- Report what you built, project tree, features, actual checks and results, known limitations, exact Mac build and installation commands and commit hash if created.
