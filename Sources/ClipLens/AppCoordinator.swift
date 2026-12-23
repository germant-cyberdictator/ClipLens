import Foundation
import AppKit
import Vision
import ClipLensCore

/// Owns the app's moving parts and orchestrates one capture cycle:
///
///   hotkey / menu → permission check → selection overlay →
///   ScreenCaptureKit capture → crop → Vision OCR → format →
///   clipboard → quiet confirmation → restore previous focus.
///
/// All UI work happens on the main actor; OCR and capture run off
/// the main thread. Overlapping captures are rejected by `isBusy`.
@MainActor
public final class AppCoordinator: NSObject {

    private let settingsRepository: SettingsRepository
    private let captureService = CaptureService()
    private let ocrService: OCRService
    private let clipboardService = ClipboardService()
    private let feedbackService = FeedbackService()
    private let permissionService = PermissionService()
    private let launchAtLoginService = LaunchAtLoginService()
    private let hotKeyManager = HotKeyManager()

    private var settings: ClipLensSettings
    private var availableLanguages: [RecognitionLanguage] = [.auto, .english, .hebrew]
    private var overlays: [SelectionOverlay] = []
    private var isBusy = false
    /// Mode to use for the capture currently in flight. "Capture Code"
    /// forces `.code` for one run without changing the saved setting.
    private var activeMode: OutputMode = .original
    private var settingsWindow: SettingsWindowController?

    public init() {
        let store = UserDefaultsSettingsStore()
        settingsRepository = SettingsRepository(store: store)
        settings = settingsRepository.load()
        let engine = VisionOCREngine()
        ocrService = OCRService(engine: engine)
        super.init()
        refreshAvailableLanguages()
        registerHotKey()
        syncLaunchAtLogin()
    }

    // MARK: - State exposed to the menu bar

    public var availableLanguages: [RecognitionLanguage] { availableLanguages }
    public var currentLanguage: RecognitionLanguage { settings.recognitionLanguage }
    public var currentOutputMode: OutputMode { settings.outputMode }
    public var launchAtLoginEnabled: Bool { settings.launchAtLogin }

    public func refreshMenuState() {
        refreshAvailableLanguages()
    }

    // MARK: - Public entry points (menu / hotkey)

    public func captureText() {
        startCapture(mode: .original)
    }

    public func captureCode() {
        startCapture(mode: .code)
    }

    public func selectLanguage(_ language: RecognitionLanguage) {
        settings.recognitionLanguage = language
        settingsRepository.save(settings)
    }

    public func selectOutputMode(_ mode: OutputMode) {
        settings.outputMode = mode
        settingsRepository.save(settings)
    }

    public func toggleLaunchAtLogin() {
        settings.launchAtLogin.toggle()
        settingsRepository.save(settings)
        syncLaunchAtLogin()
    }

    public func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(
                settings: Binding(
                    get: { [weak self] in self?.settings ?? ClipLensSettings() },
                    set: { [weak self] in
                        guard let self else { return }
                        self.settings = $0
                        self.settingsRepository.save($0)
                        self.syncLaunchAtLogin()
                    }
                ),
                availableLanguages: availableLanguages,
                onChange: { [weak self] newSettings in
                    self?.settings = newSettings
                    self?.settingsRepository.save(newSettings)
                    self?.syncLaunchAtLogin()
                },
                onShortcutChange: { [weak self] keyCode, modifiers in
                    guard let self else { return false }
                    return self.registerHotKey(keyCode: keyCode, modifiers: modifiers)
                }
            )
        }
        settingsWindow?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func showAbout() {
        let alert = NSAlert()
        alert.messageText = "ClipLens"
        alert.informativeText = "A lightweight, offline screen-region OCR utility. Select text anywhere on screen and it lands on your clipboard. No accounts, no uploads, no history."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    public func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Capture cycle

    private func startCapture(mode: OutputMode) {
        guard !isBusy else { return }
        // Capture Code forces `.code` for this run; Capture Text uses
        // the user's saved output mode. Neither clobbers the saved
        // preference.
        activeMode = mode == .code ? .code : settings.outputMode

        guard permissionService.isScreenRecordingGranted else {
            showPermissionPrompt()
            return
        }
        showOverlays()
    }

    private func showOverlays() {
        isBusy = true
        overlays = NSScreen.screens.map { screen in
            let overlay = SelectionOverlay(frame: screen.frame, showDimensions: settings.showDimensions)
            overlay.onSelection = { [weak self] selection in
                self?.handleSelection(selection, in: screen)
            }
            overlay.onCancel = { [weak self] in
                self?.handleCancel()
            }
            overlay.makeKeyAndOrderFront(nil)
            return overlay
        }
        if let first = overlays.first {
            NSApp.activate(ignoringOtherApps: true)
            first.makeKey()
        }
    }

    private func handleSelection(_ selection: PointRect, in screen: NSScreen) {
        hideOverlays()
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isBusy = false }
            do {
                let (image, _) = try await captureService.capture(screen: screen)
                // The overlay covers the whole screen, so the
                // selection is already in screen-relative points.
                guard let crop = CaptureGeometry.pixelCrop(
                    windowFrame: PointRect(x: 0, y: 0,
                                           width: screen.frame.width, height: screen.frame.height),
                    selection: selection,
                    display: CaptureGeometry.DisplayInfo(
                        bounds: PointRect(x: screen.frame.origin.x, y: screen.frame.origin.y,
                                          width: screen.frame.width, height: screen.frame.height),
                        backingScaleFactor: screen.backingScaleFactor
                    ),
                    imagePixelSize: (width: CGFloat(image.width), height: CGFloat(image.height))
                ) else {
                    feedbackService.showFailure("Selection was outside the captured display.")
                    return
                }
                guard let cropped = Self.cropImage(image, crop: crop) else {
                    feedbackService.showFailure("Could not crop the selection.")
                    return
                }
                let text = try await ocrService.recognizeText(
                    image: cropped,
                    language: settings.recognitionLanguage,
                    mode: activeMode,
                    availableLanguages: availableLanguages
                )
                if clipboardService.copy(text) {
                    feedbackService.showCopied(characterCount: text.count)
                }
            } catch {
                feedbackService.showFailure(error.localizedDescription)
            }
        }
    }

    private func handleCancel() {
        hideOverlays()
        isBusy = false
        // Previous clipboard and focus are untouched on cancellation.
    }

    private func hideOverlays() {
        for overlay in overlays {
            overlay.orderOut(nil)
        }
        overlays.removeAll()
    }

    // MARK: - Permission prompt

    private func showPermissionPrompt() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Screen Recording Permission Needed"
        alert.informativeText = "ClipLens captures a one-time image of the area you select so it can recognize the text locally. Nothing is recorded, saved, or sent anywhere. Grant Screen Recording access, then try again."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        permissionService.openScreenRecordingSettings()
    }

    // MARK: - Hotkey & launch at login

    private func registerHotKey() {
        hotKeyManager.register(
            keyCode: settings.shortcutKeyCode,
            modifiers: settings.shortcutModifiers
        ) { [weak self] in
            self?.captureText()
        }
    }

    @discardableResult
    private func registerHotKey(keyCode: UInt32, modifiers: UInt32) -> Bool {
        let ok = hotKeyManager.register(keyCode: keyCode, modifiers: modifiers) { [weak self] in
            self?.captureText()
        }
        if ok {
            settings.shortcutKeyCode = keyCode
            settings.shortcutModifiers = modifiers
            settingsRepository.save(settings)
        }
        return ok
    }

    private func syncLaunchAtLogin() {
        _ = launchAtLoginService.setEnabled(settings.launchAtLogin)
    }

    // MARK: - Languages

    private func refreshAvailableLanguages() {
        // `supportedRecognitionLanguages(for:revision:)` throws when
        // the requested revision is unavailable; fall back to the
        // full language list so the menu never goes empty.
        let supported = (try? VNRecognizeTextRequest.supportedRecognitionLanguages(
            for: .accurate, revision: VNRecognizeTextRequestRevision1
        )) ?? []
        availableLanguages = RecognitionLanguage.available(from: supported)
        if !availableLanguages.contains(settings.recognitionLanguage) {
            settings.recognitionLanguage = RecognitionLanguage.preferredDefault(
                from: availableLanguages
            )
            settingsRepository.save(settings)
        }
    }

    // MARK: - Image helpers

    private static func cropImage(_ image: CGImage, crop: CaptureGeometry.PixelCrop) -> CGImage? {
        let rect = CGRect(x: crop.originX, y: crop.originY,
                          width: crop.width, height: crop.height)
        return image.cropping(to: rect)
    }
}
