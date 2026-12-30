import AppKit
import ClipLensCore
import Combine
import os

/// Connects the parts of ClipLens and holds the state that the menu and the
/// Settings window show.
@MainActor
final class AppCoordinator: ObservableObject {

    /// What happened last, for the first line of the menu.
    @Published private(set) var status = "Ready"
    @Published private(set) var isPermitted = true
    @Published private(set) var languages = [RecognitionLanguage.automatic]
    @Published private var isLoginItem = false

    let settings: AppSettings
    let shortcuts: ShortcutController

    private let overlay = SelectionOverlay()
    private let camera = CaptureService()
    private let reader = OCRService()
    private let notice = FeedbackService()
    private lazy var settingsWindow = SettingsWindow(coordinator: self)
    private lazy var captures = makeCaptureController()

    private var isWarm = false
    /// macOS refused a capture even though it says that access is granted.
    private var wasRefused = false
    private var displayObserver: AnyCancellable?
    private var activity: NSObjectProtocol?

    init() {
        settings = AppSettings()
        shortcuts = ShortcutController(settings: settings)
    }

    func start() {
        // An app without windows can be slowed down by App Nap, and then a
        // shortcut would react late. This does not keep the Mac awake.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for the capture shortcut")

        overlay.onSelect = { [weak self] region in self?.captures.select(region) }
        overlay.onCancel = { [weak self] in self?.captures.cancelSelection() }
        displayObserver = NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.captures.displaysChanged() }

        shortcuts.onPress = { [weak self] action in self?.perform(action) }
        shortcuts.activate()
        Task {
            // The version that an update replaces may still be quitting.
            try? await Task.sleep(for: .seconds(3))
            if let failure = shortcuts.failure { warn(failure) }
        }
        Task { languages = await reader.languages() }

        refresh()
        if settings.isFirstLaunch { showSettings() }
    }

    // MARK: - Capturing

    private func makeCaptureController() -> CaptureController<ScreenRegion, CapturedImage> {
        CaptureController(platform: .init(
            isPermitted: { PermissionService.isGranted },
            showSelection: { [weak self] mode in self?.showSelection(for: mode) ?? false },
            hideSelection: { [weak self] in self?.hideSelection() },
            capture: { [camera] region in try await camera.capture(region) },
            recognize: { [reader, settings] image, mode in
                try await reader.text(in: image, mode: mode, language: settings.values.language)
            },
            copy: { text in ClipboardService.copy(text) },
            report: { [weak self] event in self?.report(event) }))
    }

    func perform(_ action: HotKeyAction) {
        diagnostics.notice("Requested: \(String(describing: action), privacy: .public)")
        switch action {
        case .captureText: captures.request(settings.values.outputMode)
        case .captureCode: captures.request(.code)
        case .cancelSelection: captures.cancelSelection()
        }
    }

    private func showSelection(for mode: OutputMode) -> Bool {
        let isVisible = overlay.show(
            hint: mode == .code ? "Drag over code to copy it · Esc cancels" : "Drag over text to copy it · Esc cancels",
            showsSize: settings.values.showDimensions)
        shortcuts.setEscapeActive(isVisible)
        guard isVisible else { return false }

        // Everything else can happen while the user is dragging.
        notice.hide()
        camera.prepare()
        if !isWarm {
            isWarm = true
            Task { await reader.warmUp(mode: mode, language: settings.values.language) }
        }
        return true
    }

    private func hideSelection() {
        shortcuts.setEscapeActive(false)
        overlay.hide()
    }

    private func report(_ event: CaptureEvent) {
        status = event.message
        switch event {
        case .selecting, .cancelled, .reading:
            break
        case .stillReading:
            notice.show(event.message, symbol: "text.viewfinder", for: nil)
        case .copied(_, let timing):
            wasRefused = false
            status += " in \(timing.total.milliseconds) ms"
            notice.show(event.message, symbol: "checkmark.circle.fill", for: .milliseconds(1200))
        case .nothingFound:
            wasRefused = false
            notice.show(event.message, symbol: "text.magnifyingglass", for: .seconds(2))
        case .noDisplay, .failed:
            warn(event.message)
        case .needsPermission:
            notice.hide()
            wasRefused = PermissionService.isGranted
            showSettings()
            PermissionService.request()
        }
        diagnostics.notice("\(self.status, privacy: .public)")
    }

    private func warn(_ message: String) {
        status = message
        notice.show(message, symbol: "exclamationmark.triangle.fill", for: .seconds(4))
    }

    // MARK: - Settings that are not just stored

    /// The chosen language, or automatic detection while Vision lacks it.
    var language: RecognitionLanguage {
        get { settings.values.language.resolved(in: languages) }
        set { settings.values.language = newValue }
    }

    /// What macOS says. Setting it asks macOS for a change, which it may refuse.
    var launchesAtLogin: Bool {
        get { isLoginItem }
        set {
            do {
                try LaunchAtLoginService.setEnabled(newValue)
            } catch {
                warn("Launch at Login did not change. \(error.localizedDescription)")
            }
            if newValue, LaunchAtLoginService.needsApproval {
                warn("Allow ClipLens under Login Items in System Settings.")
                LaunchAtLoginService.openSystemSettings()
            }
            refresh()
        }
    }

    /// Reads what can change outside ClipLens.
    func refresh() {
        isPermitted = PermissionService.isGranted && !wasRefused
        isLoginItem = LaunchAtLoginService.isEnabled
    }

    /// Reads drawn text to show that recognition works, without looking at
    /// the screen or touching the clipboard.
    func testRecognition() {
        notice.show("Testing text recognition…", symbol: "text.viewfinder", for: nil)
        Task {
            do {
                if try await reader.readsSampleCorrectly() {
                    status = "Text recognition works"
                    notice.show(status, symbol: "checkmark.circle.fill", for: .seconds(2))
                } else {
                    warn("Text recognition misread the sample.")
                }
            } catch {
                warn("Text recognition failed. \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Windows

    /// - Parameter action: Start recording a new shortcut for this right away.
    func showSettings(recording action: HotKeyAction? = nil) {
        settingsWindow.show()
        if let action { shortcuts.startRecording(action) }
    }

    func showAbout() {
        let credits = NSMutableAttributedString(
            string: "Select an area of the screen and its text is on the clipboard. Apple Vision reads it on this Mac. "
                + "ClipLens keeps no pictures and no history, and never connects to the internet.",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])
        if let license = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
            credits.append(NSAttributedString(
                string: "\n\nMIT License", attributes: [.font: NSFont.systemFont(ofSize: 11), .link: license]))
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    /// Screen Recording access only takes effect in a new process. The new
    /// copy quits this one as soon as it runs.
    func reopen() {
        Task {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            do {
                _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
            } catch {
                warn("ClipLens could not reopen. \(error.localizedDescription)")
            }
        }
    }
}
