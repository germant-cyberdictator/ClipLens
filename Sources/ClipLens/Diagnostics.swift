import Foundation
import os

/// Privacy-safe activation diagnostics.
///
/// Every event records only *that* a stage happened — never keystrokes,
/// screen contents, recognized text, or clipboard contents. Events go
/// to the unified log (`log stream --predicate 'subsystem ==
/// "com.cliplens.ClipLens"'`) and, where useful, to the coordinator's
/// `lastStatus` line in the menu, so the Mac reviewer can tell apart
/// "the shortcut never fired" from "it fired but the overlay failed".
enum ClipLensDiagnostics {

    private static let logger = Logger(subsystem: "com.cliplens.ClipLens", category: "activation")

    static func shortcutRegistered() {
        logger.info("shortcut registered")
    }

    static func shortcutRegistrationFailed(_ reason: String) {
        // Reason is a fixed, user-facing string (no keystroke data).
        logger.warning("shortcut registration failed: \(reason, privacy: .public)")
    }

    static func shortcutCallbackReceived() {
        logger.info("shortcut callback received")
    }

    static func captureAccepted() {
        logger.info("capture request accepted")
    }

    static func captureRejected(_ reason: String) {
        logger.info("capture request rejected: \(reason, privacy: .public)")
    }

    static func overlayPresented(displayCount: Int) {
        logger.info("overlay presented on \(displayCount, privacy: .public) display(s)")
    }

    static func overlayMouseDownReceived() {
        logger.info("overlay received mouse-down")
    }

    static func selectionCompleted() {
        logger.info("selection completed")
    }

    static func selectionCancelled() {
        logger.info("selection cancelled")
    }

    static func captureReturnedToIdle() {
        logger.info("capture cycle returned to idle")
    }
}
