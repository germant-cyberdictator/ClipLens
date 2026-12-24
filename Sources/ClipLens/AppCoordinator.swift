import Foundation
import AppKit
import Vision
import SwiftUI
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
    private let visionEngine = VisionOCREngine()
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
    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
    }
    private(set) var lastStatus = "Ready · " + AppCoordinator.version

    private func fail(_ reason: String) {
        lastStatus = reason
        feedbackService.showFailure(reason)
    }

    /// No screen access, clipboard changes or image files.
    func testOCR() {
        guard !isBusy else { return }
        isBusy = true
        lastStatus = "Testing Vision…"
        Task { @MainActor in
            defer { isBusy = false }
            let passed: Bool
            do {
                passed = try await ocrService.selfTest()
                lastStatus = passed ? "Vision test passed" : "Vision test read the sample incorrectly"
            } catch {
                lastStatus = "Vision test failed · " + error.localizedDescription
            }
            let alert = NSAlert()
            alert.messageText = lastStatus
            alert.informativeText = "This test reads a generated English sample. It does not capture the screen or change the clipboard."
            alert.runModal()
        }
    }
    /// The app that was frontmost before the overlay appeared, so
    /// focus can be restored when the capture cycle ends.
    private var previouslyFocusedApp: NSRunningApplication?
    /// Mode to use for the capture currently in flight. "Capture Code"
    /// forces `.code` for one run without changing the saved setting.
    private var activeMode: OutputMode = .original
    private var settingsWindow: SettingsWindowController?

    public override init() {
        let store = UserDefaultsSettingsStore()
        settingsRepository = SettingsRepository(store: store)
        settings = settingsRepository.load()
        ocrService = OCRService(engine: visionEngine)
        super.init()
        refreshAvailableLanguages()
        registerHotKey()
        syncLaunchAtLogin()
    }

    // MARK: - State exposed to the menu bar

    public var availableRecognitionLanguages: [RecognitionLanguage] { availableLanguages }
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
        alert.messageText = "ClipLens " + Self.version
        alert.informativeText = """
        Created by Tsveer LLC
        Copyright © 2026 Tsveer LLC · MIT License

        Select a screen region to copy text. Apple Vision reads it on this Mac. ClipLens keeps no screenshots or text history.
        """
        alert.addButton(withTitle: "OK")
        if let license = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
            alert.addButton(withTitle: "View License")
            if alert.runModal() == .alertSecondButtonReturn {
                NSWorkspace.shared.open(license)
            }
        } else {
            alert.runModal()
        }
    }

    public func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Capture cycle

    private func startCapture(mode: OutputMode) {
        guard !isBusy else {
            ClipLensDiagnostics.captureRejected("busy")
            return
        }
        // Capture Code forces `.code` for this run; Capture Text uses
        // the user's saved output mode. Neither clobbers the saved
        // preference.
        activeMode = mode == .code ? .code : settings.outputMode

        if !permissionService.isScreenRecordingGranted {
            // Request on the user's action: this is what triggers the
            // system prompt. If still not granted, explain and offer
            // the System Settings page.
            if !permissionService.requestScreenRecording()
                || !permissionService.isScreenRecordingGranted {
                lastStatus = "Screen Recording access required"
                ClipLensDiagnostics.captureRejected("permission denied")
                showPermissionPrompt()
                return
            }
        }
        ClipLensDiagnostics.captureAccepted()
        showOverlays()
    }

    private func showOverlays() {
        guard !NSScreen.screens.isEmpty else {
            // No overlay can ever complete or cancel this cycle, so
            // leave `isBusy` untouched instead of wedging every
            // future capture behind it.
            lastStatus = "No display available"
            ClipLensDiagnostics.captureRejected("no display")
            return
        }
        isBusy = true
        lastStatus = "Waiting for selection"
        previouslyFocusedApp = NSWorkspace.shared.frontmostApplication
        // Activate before ordering or keying anything: a borderless
        // window on an inactive LSUIElement app does not reliably
        // become key, which left the overlay deaf to Escape.
        NSApp.activate(ignoringOtherApps: true)
        overlays = NSScreen.screens.map { screen in
            let overlay = SelectionOverlay(frame: screen.frame, showDimensions: settings.showDimensions)
            overlay.onSelection = { [weak self] selection in
                self?.handleSelection(selection, in: screen)
            }
            overlay.onCancel = { [weak self] in
                self?.handleCancel()
            }
            overlay.onMouseDown = { ClipLensDiagnostics.overlayMouseDownReceived() }
            overlay.makeKeyAndOrderFront(nil)
            return overlay
        }
        overlays.first?.makeKey()
        ClipLensDiagnostics.overlayPresented(displayCount: overlays.count)
    }

    private func handleSelection(_ selection: PointRect, in screen: NSScreen) {
        ClipLensDiagnostics.selectionCompleted()
        lastStatus = "Capturing selection…"
        hideOverlays()
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.isBusy = false
                self.restorePreviousFocus()
                ClipLensDiagnostics.captureReturnedToIdle()
            }
            do {
                let (image, _) = try await captureService.capture(screen: screen)
                // The overlay window's frame is the screen's frame in
                // global AppKit coordinates; the selection is in the
                // overlay's local coordinates. Pass the actual global
                // origin so pixelCrop can offset against the display.
                guard let crop = CaptureGeometry.pixelCrop(
                    windowFrame: PointRect(x: screen.frame.origin.x, y: screen.frame.origin.y,
                                           width: screen.frame.width, height: screen.frame.height),
                    selection: selection,
                    display: CaptureGeometry.DisplayInfo(
                        bounds: PointRect(x: screen.frame.origin.x, y: screen.frame.origin.y,
                                          width: screen.frame.width, height: screen.frame.height),
                        backingScaleFactor: screen.backingScaleFactor
                    ),
                    imagePixelSize: (width: CGFloat(image.width), height: CGFloat(image.height))
                ) else {
                    fail("Selection was outside the captured display.")
                    return
                }
                guard let cropped = Self.cropImage(image, crop: crop) else {
                    fail("Could not crop the selection.")
                    return
                }
                lastStatus = "Recognizing text…"
                let text = try await ocrService.recognizeText(
                    image: cropped,
                    language: settings.recognitionLanguage,
                    mode: activeMode,
                    availableLanguages: availableLanguages
                )
                if clipboardService.copy(text) {
                    lastStatus = "Copied " + String(text.count) + " characters"
                    feedbackService.showCopied(characterCount: text.count)
                } else {
                    fail("Clipboard write failed")
                }
            } catch {
                fail(error.localizedDescription)
            }
        }
    }

    private func handleCancel() {
        ClipLensDiagnostics.selectionCancelled()
        lastStatus = "Selection cancelled"
        hideOverlays()
        isBusy = false
        restorePreviousFocus()
        ClipLensDiagnostics.captureReturnedToIdle()
        // Previous clipboard is untouched on cancellation.
    }

    private func hideOverlays() {
        for overlay in overlays {
            overlay.orderOut(nil)
        }
        overlays.removeAll()
    }

    /// Hand focus back to the app the user was in before capturing.
    private func restorePreviousFocus() {
        if let app = previouslyFocusedApp, app != NSRunningApplication.current {
            app.activate(options: [])
        }
        previouslyFocusedApp = nil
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

    var shortcutName: String {
        settings.shortcutDescription(keyCode: settings.shortcutKeyCode, modifiers: settings.shortcutModifiers)
    }

    var shortcutActive: Bool { hotKeyManager.isRegistered }

    private func registerHotKey() {
        hotKeyManager.onPress = { [weak self] in
            guard NSApp.modalWindow == nil else {
                // A ClipLens alert or shortcut prompt is up; a capture
                // started now would stack modals. Report it instead of
                // silently dropping the press.
                ClipLensDiagnostics.captureRejected("modal session active")
                return
            }
            self?.captureText()
        }
        if !hotKeyManager.register(keyCode: settings.shortcutKeyCode, modifiers: settings.shortcutModifiers) {
            fail(hotKeyManager.failure ?? "Shortcut unavailable")
        }
    }

    func changeShortcut() {
        NSApp.activate(ignoringOtherApps: true)
        let prompt = NSAlert()
        prompt.messageText = "Press a new capture shortcut"
        prompt.informativeText = "Include Control, Option or Command. Try ⌘ ⇧ 2. Escape cancels."
        prompt.addButton(withTitle: "Cancel")
        var choice: (UInt32, UInt32)?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { NSApp.abortModal(); return nil }
            var mods: UInt32 = 0
            if event.modifierFlags.contains(.control) { mods |= ClipLensSettings.modifierControl }
            if event.modifierFlags.contains(.option) { mods |= ClipLensSettings.modifierOption }
            if event.modifierFlags.contains(.command) { mods |= ClipLensSettings.modifierCommand }
            guard mods != 0, !event.isARepeat else { NSSound.beep(); return nil }
            if event.modifierFlags.contains(.shift) { mods |= ClipLensSettings.modifierShift }
            choice = (UInt32(event.keyCode), mods)
            NSApp.stopModal()
            return nil
        }
        prompt.runModal()
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let (key, mods) = choice, registerHotKey(keyCode: key, modifiers: mods) {
            settingsWindow?.close()
            settingsWindow = nil
        }
    }

    @discardableResult
    private func registerHotKey(keyCode: UInt32, modifiers: UInt32) -> Bool {
        guard hotKeyManager.register(keyCode: keyCode, modifiers: modifiers) else {
            let message = hotKeyManager.failure ?? "Shortcut unavailable"
            lastStatus = message
            let alert = NSAlert()
            alert.messageText = message
            alert.informativeText = shortcutActive ? "Still using " + shortcutName : "Use Capture Text from the menu or choose another shortcut."
            alert.runModal()
            return false
        }
        settings.shortcutKeyCode = keyCode
        settings.shortcutModifiers = modifiers
        settingsRepository.save(settings)
        lastStatus = "Shortcut saved · " + shortcutName
        feedbackService.showShortcut(shortcutName)
        return true
    }

    private func syncLaunchAtLogin() {
        _ = launchAtLoginService.setEnabled(settings.launchAtLogin)
    }

    // MARK: - Languages

    private func refreshAvailableLanguages() {
        let request = VNRecognizeTextRequest()
        request.revision = visionEngine.activeRevision
        request.recognitionLevel = .accurate
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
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
