import AppKit
import ClipLensCore
import Combine
import os

/// Keeps the user's shortcuts active and records new ones.
@MainActor
final class ShortcutController: ObservableObject {

    /// The action whose new shortcut is being typed in the Settings window.
    @Published private(set) var recording: HotKeyAction?
    /// Why the shortcut that was just typed cannot be used.
    @Published private(set) var refusal: String?
    /// Why a saved shortcut does not work at the moment.
    @Published private(set) var failure: String?

    var onPress: (HotKeyAction) -> Void = { _ in }

    private let settings: AppSettings
    private let hotKeys = HotKeyManager()
    private var keyMonitor: Any?
    private var retry: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
        hotKeys.onPress = { [weak self] in self?.pressed($0) }
    }

    subscript(action: HotKeyAction) -> Shortcut? {
        switch action {
        case .captureText: return settings.values.textShortcut
        case .captureCode: return settings.values.codeShortcut
        case .cancelSelection: return .escape
        }
    }

    // MARK: - Keeping shortcuts active

    /// Registers every shortcut that is not active yet. macOS refuses one
    /// that another app holds, so this keeps trying until that app lets go.
    func activate() {
        var failure: String?
        for action in [HotKeyAction.captureCode, .captureText] {
            guard let shortcut = self[action] else { continue }
            do {
                try hotKeys.register(shortcut, for: action)
            } catch {
                failure = "\(shortcut.displayName) does not work. \(error.localizedDescription)"
            }
        }
        if failure != self.failure {
            self.failure = failure
            diagnostics.notice("Shortcuts: \(failure ?? "all active", privacy: .public)")
        }

        retry?.cancel()
        guard failure != nil else { return }
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.activate() }
        }
    }

    /// Lets Escape cancel a selection even when macOS gives the keyboard to
    /// another app. Taken only for as long as a selection is visible.
    func setEscapeActive(_ isActive: Bool) {
        if isActive {
            try? hotKeys.register(.escape, for: .cancelSelection)
        } else {
            hotKeys.unregister(.cancelSelection)
        }
    }

    private func pressed(_ action: HotKeyAction) {
        // ClipLens's own shortcuts do not reach its window as typed keys. In
        // any other app they must do their job, even with Settings left open.
        if recording != nil, NSApp.isActive, let shortcut = self[action] {
            typed(shortcut)
        } else {
            stopRecording()
            onPress(action)
        }
    }

    // MARK: - Recording a new shortcut

    func startRecording(_ action: HotKeyAction) {
        stopRecording()
        recording = action
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if !event.isARepeat { self?.typed(Shortcut(event)) }
            return nil
        }
    }

    func stopRecording() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        recording = nil
        refusal = nil
    }

    /// Uses `shortcut` for `action` from now on and saves it. When it cannot
    /// be used, `refusal` says why and the previous one stays active.
    @discardableResult
    func assign(_ shortcut: Shortcut, to action: HotKeyAction) -> Bool {
        if let reason = reasonToRefuse(shortcut, for: action) {
            refusal = reason
            return false
        }
        do {
            try hotKeys.register(shortcut, for: action)
        } catch {
            refusal = "\(shortcut.displayName) cannot be used. \(error.localizedDescription)"
            return false
        }
        if action == .captureText {
            settings.values.textShortcut = shortcut
        } else {
            settings.values.codeShortcut = shortcut
        }
        refusal = nil
        activate()
        return true
    }

    func removeCodeShortcut() {
        stopRecording()
        hotKeys.unregister(.captureCode)
        settings.values.codeShortcut = nil
        activate()
    }

    private func typed(_ shortcut: Shortcut) {
        guard let action = recording else { return }
        if shortcut == .escape || assign(shortcut, to: action) {
            stopRecording()
        } else {
            NSSound.beep()
        }
    }

    private func reasonToRefuse(_ shortcut: Shortcut, for action: HotKeyAction) -> String? {
        if let problem = shortcut.problem { return problem }
        let other: HotKeyAction = action == .captureText ? .captureCode : .captureText
        if self[other] == shortcut { return "\(shortcut.displayName) is already in use by ClipLens." }
        if HotKeyManager.isUsedByMacOS(shortcut) { return "macOS uses \(shortcut.displayName) itself." }
        return nil
    }
}
