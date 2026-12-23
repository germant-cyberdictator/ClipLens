import Foundation
import AppKit

/// Screen Recording permission handling.
///
/// macOS gates screen capture behind the Screen Recording privacy
/// toggle. ClipLens checks before capturing and, when denied, shows
/// an explanation with a button that opens the right System Settings
/// page. No administrator privileges are involved.
public final class PermissionService: Sendable {

    public init() {}

    /// Whether screen capture is currently permitted. Checking does
    /// not prompt; the prompt appears only when a capture is attempted.
    public var isScreenRecordingGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Request permission (triggers the system prompt when needed).
    /// Returns the resulting grant state.
    @discardableResult
    public func requestScreenRecording() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    /// Open the Screen Recording page in System Settings.
    public func openScreenRecordingSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
        NSWorkspace.shared.open(url)
    }
}
