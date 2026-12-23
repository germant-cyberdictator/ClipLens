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
                ShortcutButton(settings: settings, apply: onShortcutChange)
                    .frame(height: 30)
                Button("Reset to ⌃ ⌥ ⌘ T") {
                    let d = ClipLensSettings.defaultShortcut
                    if onShortcutChange(d.keyCode, d.modifiers) {
                        settings.shortcutKeyCode = d.keyCode
                        settings.shortcutModifiers = d.modifiers
                    }
                }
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

private struct ShortcutButton: NSViewRepresentable {
    let settings: ClipLensSettings
    let apply: (UInt32, UInt32) -> Bool
    func makeNSView(context: Context) -> Recorder {
        let button = Recorder()
        button.bezelStyle = .rounded
        button.target = button
        button.action = #selector(Recorder.beginRecording)
        return button
    }
    func updateNSView(_ button: Recorder, context: Context) {
        button.apply = apply
        button.normalTitle = "Change " + settings.shortcutDescription(
            keyCode: settings.shortcutKeyCode, modifiers: settings.shortcutModifiers)
        if button.monitor == nil { button.title = button.normalTitle }
    }
    static func dismantleNSView(_ button: Recorder, coordinator: ()) { button.stop() }
}

private final class Recorder: NSButton {
    var apply: ((UInt32, UInt32) -> Bool)?
    var monitor: Any?
    var normalTitle = ""
    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        title = normalTitle
    }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stop() }
        super.viewWillMove(toWindow: newWindow)
    }
    @objc func beginRecording() {
        if monitor != nil { stop(); return }
        title = "Press shortcut or Escape"
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window?.isKeyWindow == true else { return event }
            if event.keyCode == 53 { self.stop(); return nil }
            let flags = event.modifierFlags
            var mods: UInt32 = 0
            if flags.contains(.command) { mods |= ClipLensSettings.modifierCommand }
            if flags.contains(.control) { mods |= ClipLensSettings.modifierControl }
            if flags.contains(.option) { mods |= ClipLensSettings.modifierOption }
            guard mods != 0 else { NSSound.beep(); return nil }
            if flags.contains(.shift) { mods |= ClipLensSettings.modifierShift }
            let key = UInt32(event.keyCode)
            if self.apply?(key, mods) == true {
                self.normalTitle = "Change " + ClipLensSettings().shortcutDescription(keyCode: key, modifiers: mods)
            } else { NSSound.beep() }
            self.stop()
            return nil
        }
    }
}
