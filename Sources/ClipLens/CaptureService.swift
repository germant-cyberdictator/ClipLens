import Foundation
import AppKit
import ScreenCaptureKit
import CoreGraphics
import ClipLensCore

/// Errors surfaced by capture. The UI turns these into a quiet
/// "nothing copied" state rather than an alert.
public enum CaptureError: LocalizedError, Sendable {
    case permissionDenied
    case noDisplay
    case captureFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen Recording permission is required to capture."
        case .noDisplay:
            return "No display was available for capture."
        case .captureFailed(let message):
            return "Capture failed: \(message)"
        }
    }
}

/// On-demand ScreenCaptureKit capture. A fresh `SCShareableContent`
/// snapshot is taken per capture and a single `SCScreenshotManager`
/// call grabs the frame; no persistent stream or recording is kept.
/// The returned `CGImage` lives only in memory.
@MainActor public final class CaptureService {

    public init() {}

    /// Capture the full display containing `globalPoint` (AppKit global
    /// coordinates, bottom-left origin).
    public func captureDisplay(at globalPoint: CGPoint) async throws -> (image: CGImage, display: NSScreen) {
        guard let screen = Self.screen(containing: globalPoint) else {
            throw CaptureError.noDisplay
        }
        return try await capture(screen: screen)
    }

    public func capture(screen: NSScreen) async throws -> (image: CGImage, display: NSScreen) {
        guard let displayID = screen.displayID else {
            throw CaptureError.noDisplay
        }
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.current
        } catch {
            throw Self.mapError(error)
        }
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CaptureError.noDisplay
        }
        // The screenshot is captured at the display's native backing
        // resolution by default; no pixel-size properties exist on
        // SCStreamConfiguration for still captures.
        let configuration = SCStreamConfiguration()
        configuration.width = Int((screen.frame.width * screen.backingScaleFactor).rounded())
        configuration.height = Int((screen.frame.height * screen.backingScaleFactor).rounded())
        configuration.showsCursor = false
        configuration.capturesAudio = false
        let ownWindows = content.windows.filter {
            $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
        }

        do {
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(display: display, excludingWindows: ownWindows),
                configuration: configuration
            )
            return (image, screen)
        } catch {
            throw Self.mapError(error)
        }
    }

    private static func mapError(_ error: Error) -> CaptureError {

        // ScreenCaptureKit reports a missing Screen Recording grant
        // as a CGError-domain error (kCGErrorScreenCaptureNotPermitted)
        // or, on some revisions, as a ScreenCaptureKit domain error
        // whose description mentions permission. Match defensively
        // instead of trusting a single numeric code.
        let description = error.localizedDescription.lowercased()
        if description.contains("permission")
            || description.contains("screen recording") {
            return .permissionDenied
        }
        return .captureFailed(error.localizedDescription)
    }

    public static func screen(containing point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
            ?? NSScreen.main
    }
}

private extension NSScreen {
    /// The CGDirectDisplayID backing this screen.
    var displayID: CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return deviceDescription[key] as? CGDirectDisplayID
    }
}
