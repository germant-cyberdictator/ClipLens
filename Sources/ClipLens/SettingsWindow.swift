import SwiftUI
import AppKit
import ClipLensCore

/// SwiftUI settings window. Presented from the menu-bar menu; the app
/// itself stays menu-bar-only otherwise.
struct SettingsView: View {
    @Binding var settings: ClipLensSettings
    let availableLanguages: [RecognitionLanguage]
    let onChange: (ClipLensSettings) -> Void
    let onShortcutChange: (UInt32, UInt32) -> Bool
    @State private var recordingShortcut = false

    /// Map SwiftUI `KeyEquivalent` values back to Carbon virtual
    /// key codes for the letters and digits users realistically pick.
    private static func carbonKeyCode(for key: KeyEquivalent) -> UInt32? {
        switch key {
        case "a": return 0x00
        case "s": return 0x01
        case "d": return 0x02
        case "f": return 0x03
        case "h": return 0x04
        case "g": return 0x05
        case "z": return 0x06
        case "x": return 0x07
        case "c": return 0x08
        case "v": return 0x09
        case "b": return 0x0B
        case "q": return 0x0C
        case "w": return 0x0D
        case "e": return 0x0E
        case "r": return 0x0F
        case "y": return 0x10
        case "t": return 0x11
        case "u": return 0x12
        case "i": return 0x13
        case "o": return 0x14
        case "p": return 0x15
        case "1": return 0x1A
        case "2": return 0x1B
        case "3": return 0x1C
        case "4": return 0x1D
        case "6": return 0x1E
        case "5": return 0x1F
        case "9": return 0x21
        case "7": return 0x22
        case "-": return 0x23
        case "8": return 0x24
        case "0": return 0x25
        case "m": return 0x34
        case "n": return 0x33
        case ",": return 0x2B
        case ".": return 0x2F
        default: return nil
        }
    }

    var body: some View {
        Form {
            Section("Recognition") {
                Picker("Language", selection: Binding(
                    get: { settings.recognitionLanguage },
                    set: { newValue in
                        settings.recognitionLanguage = newValue
                        onChange(settings)
                    }
                )) {
                    ForEach(availableLanguages) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                Picker("Output Mode", selection: Binding(
                    get: { settings.outputMode },
                    set: { newValue in
                        settings.outputMode = newValue
                        onChange(settings)
                    }
                )) {
                    ForEach(OutputMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            Section("Capture") {
                Toggle("Show selection dimensions", isOn: Binding(
                    get: { settings.showDimensions },
                    set: { newValue in
                        settings.showDimensions = newValue
                        onChange(settings)
                    }
                ))
                Toggle("Launch at login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { newValue in
                        settings.launchAtLogin = newValue
                        onChange(settings)
                    }
                ))
            }

            Section("Global Shortcut") {
                HStack {
                    Text(settings.shortcutDescription(
                        keyCode: settings.shortcutKeyCode,
                        modifiers: settings.shortcutModifiers
                    ))
                    .font(.system(.body, design: .monospaced))
                    Spacer()
                    Button(recordingShortcut ? "Press a key combination…" : "Change…") {
                        recordingShortcut = true
                    }
                    .disabled(recordingShortcut)
                    Button("Reset to ⌃ ⌥ ⌘ T") {
                        let shortcut = ClipLensSettings.defaultShortcut
                        if onShortcutChange(shortcut.keyCode, shortcut.modifiers) {
                            settings.shortcutKeyCode = shortcut.keyCode
                            settings.shortcutModifiers = shortcut.modifiers
                            onChange(settings)
                        }
                    }
                }
                if recordingShortcut {
                    Text("Press a key combination now. Escape cancels and keeps the current shortcut.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .onKeyPress { press in
                guard recordingShortcut else { return .ignored }
                if press.key == .escape {
                    recordingShortcut = false
                    return .handled
                }
                // Require at least one modifier so the shortcut does
                // not shadow ordinary typing.
                let mods = press.modifiers
                guard mods.contains(.control) || mods.contains(.option)
                        || mods.contains(.command) || mods.contains(.shift) else {
                    return .ignored
                }
                var carbonModifiers: UInt32 = 0
                if mods.contains(.control) { carbonModifiers |= ClipLensSettings.modifierControl }
                if mods.contains(.option) { carbonModifiers |= ClipLensSettings.modifierOption }
                if mods.contains(.shift) { carbonModifiers |= ClipLensSettings.modifierShift }
                if mods.contains(.command) { carbonModifiers |= ClipLensSettings.modifierCommand }
                if let keyCode = Self.carbonKeyCode(for: press.key) {
                    if onShortcutChange(keyCode, carbonModifiers) {
                        settings.shortcutKeyCode = keyCode
                        settings.shortcutModifiers = carbonModifiers
                        onChange(settings)
                    }
                }
                recordingShortcut = false
                return .handled
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(width: 440)
    }
}

/// Hosts the SwiftUI settings view in a native window.
final class SettingsWindowController: NSWindowController {
    init(settings: Binding<ClipLensSettings>,
         availableLanguages: [RecognitionLanguage],
         onChange: @escaping (ClipLensSettings) -> Void,
         onShortcutChange: @escaping (UInt32, UInt32) -> Bool) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        window.title = "ClipLens Settings"
        window.center()
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: SettingsView(
            settings: settings,
            availableLanguages: availableLanguages,
            onChange: onChange,
            onShortcutChange: onShortcutChange
        ))
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
