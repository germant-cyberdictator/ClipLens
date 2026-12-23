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
                    Button("Reset to ⌃ ⌥ ⌘ T") {
                        let shortcut = ClipLensSettings.defaultShortcut
                        if onShortcutChange(shortcut.keyCode, shortcut.modifiers) {
                            settings.shortcutKeyCode = shortcut.keyCode
                            settings.shortcutModifiers = shortcut.modifiers
                            onChange(settings)
                        }
                    }
                }
                Text("Custom key capture is intentionally deferred; use the reset button to restore the default combination.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
