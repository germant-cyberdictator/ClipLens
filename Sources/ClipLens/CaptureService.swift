import Foundation
import AppKit
import ScreenCaptureKit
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
public final class CaptureService: Sendable {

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
            content = try await SCShareableContent.excludingWindows([])
        } catch {
            throw Self.mapError(error)
        }
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CaptureError.noDisplay
        }
        let configuration = SCStreamConfiguration()
        // Capture at the display's native backing resolution.
        configuration.sourceRect = CGRect(origin: .zero, size: display.frame.size)
        configuration.pixelWidth = Int(display.frame.width * screen.backingScaleFactor)
        configuration.pixelHeight = Int(display.frame.height * screen.backingScaleFactor)
        configuration.showsCursor = false
        configuration.capturesAudio = false
        configuration.queueDepth = 1

        do {
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(display: display),
                configuration: configuration
            )
            return (image, screen)
        } catch {
            throw Self.mapError(error)
        }
    }

    private static func mapError(_ error: Error) -> CaptureError {
        let nsError = error as NSError
        // ScreenCaptureKit reports a missing Screen Recording grant
        // as a CGError-domain error (kCGErrorScreenCaptureNotPermitted)
        // or, on some revisions, as a ScreenCaptureKit domain error
        // whose description mentions permission. Match defensively
        // instead of trusting a single numeric code.
        let description = error.localizedDescription.lowercased()
        if nsError.domain == CGErrorDomain
            || description.contains("permission")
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
