import AppKit
import CoreGraphics

/// The Screen Recording permission. macOS requires it for any app that reads
/// pixels of other apps, even for a single picture.
enum PermissionService {

    /// Checking never shows a prompt. A running app may keep seeing "no" until
    /// it is opened again after the user has allowed it.
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows the system prompt the first time, and makes ClipLens appear in
    /// the list in System Settings.
    static func request() {
        _ = CGRequestScreenCaptureAccess()
    }

    /// Opens that list. Asking first makes sure that ClipLens is in it.
    @MainActor static func openSystemSettings() {
        request()
        let page = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        if let url = URL(string: page) { NSWorkspace.shared.open(url) }
    }
}
