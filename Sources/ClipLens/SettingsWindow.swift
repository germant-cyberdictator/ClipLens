import AppKit
import ClipLensCore
import SwiftUI

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let coordinator: AppCoordinator
    private let window: NSWindow

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        let content = NSHostingController(rootView: SettingsView(coordinator: coordinator))
        content.sizingOptions = []
        window = NSWindow(contentViewController: content)
        super.init()
        window.title = "ClipLens Settings"
        window.styleMask = [.titled, .closable, .resizable]
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 480, height: 600))
        window.contentMinSize = NSSize(width: 420, height: 320)
        window.center()
        window.delegate = self
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Should macOS keep another app active, the window still has to show.
        window.orderFrontRegardless()
        coordinator.refresh()
    }

    /// The user may be coming back from System Settings.
    func windowDidBecomeKey(_ notification: Notification) { coordinator.refresh() }

    func windowDidResignKey(_ notification: Notification) { coordinator.shortcuts.stopRecording() }
    func windowWillClose(_ notification: Notification) { coordinator.shortcuts.stopRecording() }
}

@MainActor
private struct SettingsView: View {
    @ObservedObject private var coordinator: AppCoordinator
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var shortcuts: ShortcutController

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        settings = coordinator.settings
        shortcuts = coordinator.shortcuts
    }

    var body: some View {
        Form {
            if !coordinator.isPermitted { access }
            shortcutSection
            recognition
            general
        }
        .formStyle(.grouped)
    }

    // MARK: - Screen Recording access

    private var access: some View {
        Section("Screen Recording Access Needed") {
            Text("""
            ClipLens takes one picture of the area you select and reads its text on this Mac. The picture is never \
            saved or sent anywhere. macOS calls this Screen Recording and asks for your permission.
            """)
            Text("Turn on ClipLens in System Settings, then reopen it. If it is already on, turn it off and on again.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Open System Settings") { PermissionService.openSystemSettings() }
                Button("Reopen ClipLens") { coordinator.reopen() }
            }
        }
    }

    // MARK: - Shortcuts

    private var shortcutSection: some View {
        Section("Shortcuts") {
            LabeledContent("Capture Text") {
                HStack {
                    if shortcuts[.captureText] != .standard {
                        Button("Reset to \(Shortcut.standard.displayName)") {
                            shortcuts.stopRecording()
                            shortcuts.assign(.standard, to: .captureText)
                        }
                    }
                    recorder(for: .captureText)
                }
            }
            LabeledContent("Capture Code") {
                HStack {
                    if shortcuts[.captureCode] != nil {
                        Button("Remove") { shortcuts.removeCodeShortcut() }
                    }
                    recorder(for: .captureCode)
                }
            }
            if let message = shortcuts.refusal ?? shortcuts.failure {
                Label(message, systemImage: "exclamationmark.triangle")
            }
        }
    }

    private func recorder(for action: HotKeyAction) -> some View {
        let isRecording = shortcuts.recording == action
        return Button(isRecording ? "Type a shortcut…" : shortcuts[action]?.displayName ?? "Record Shortcut") {
            if isRecording { shortcuts.stopRecording() } else { shortcuts.startRecording(action) }
        }
    }

    // MARK: - Recognition and general

    private var recognition: some View {
        Section("Recognition") {
            Picker("Language", selection: $coordinator.language) {
                ForEach(coordinator.languages) { Text($0.displayName).tag($0) }
            }
            Picker("Output Mode", selection: $settings.values.outputMode) {
                ForEach(OutputMode.allCases) { Text($0.displayName).tag($0) }
            }
            LabeledContent("Read a sample") {
                Button("Test Recognition") { coordinator.testRecognition() }
            }
        }
    }

    private var general: some View {
        Section("General") {
            Toggle("Show size while selecting", isOn: $settings.values.showDimensions)
            Toggle("Launch at Login", isOn: $coordinator.launchesAtLogin)
        }
    }
}
