import ClipLensCore
import CoreGraphics
import Foundation
import ScreenCaptureKit
import os

/// The selected part of one display.
struct ScreenRegion: Sendable {
    let displayID: CGDirectDisplayID
    let region: CaptureRegion
}

/// A picture of the selected area. It only ever exists in memory.
struct CapturedImage: @unchecked Sendable {
    let image: CGImage
    /// Pixels per point of the display it came from.
    let scale: CGFloat
}

enum CaptureError: LocalizedError {
    case displayGone

    var errorDescription: String? { "The display is no longer connected." }
}

/// Takes one picture of the selected area with ScreenCaptureKit.
@MainActor
final class CaptureService {
    private var prepared: Task<SCShareableContent, Error>?

    /// Asks macOS which displays and apps there are, which takes a moment.
    /// Doing it while the user is still dragging hides that delay.
    func prepare() {
        prepared = Task { try await SCShareableContent.current }
    }

    func capture(_ target: ScreenRegion) async throws -> CapturedImage {
        do {
            // Only the selected pixels, instead of a whole Retina display.
            if let content = try await prepared?.value {
                return try await picture(of: target, in: content, wholeDisplay: false)
            }
        } catch {
            if isDenied(error) { throw ScreenAccessDenied() }
            diagnostics.error("Direct capture failed: \(error.localizedDescription, privacy: .public)")
        }
        try Task.checkCancellation()

        // Displays may have changed since the selection appeared. Start over
        // and take the long way: capture everything, then cut out the part.
        do {
            return try await picture(of: target, in: SCShareableContent.current, wholeDisplay: true)
        } catch {
            throw isDenied(error) ? ScreenAccessDenied() : error
        }
    }

    private func isDenied(_ error: Error) -> Bool {
        (error as? SCStreamError)?.code == .userDeclined
    }

    private func picture(
        of target: ScreenRegion, in content: SCShareableContent, wholeDisplay: Bool
    ) async throws -> CapturedImage {
        guard let display = content.displays.first(where: { $0.displayID == target.displayID }) else {
            throw CaptureError.displayGone
        }
        // The overlay may not have left the screen yet. Keeping ClipLens out
        // of the picture makes sure that it never dims the text.
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        let filter = SCContentFilter(
            display: display, excludingApplications: content.applications.filter { $0.processID == ownProcess },
            exceptingWindows: [])

        let scale = target.region.scale
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = false
        if wholeDisplay {
            configuration.width = Int((CGFloat(display.width) * scale).rounded())
            configuration.height = Int((CGFloat(display.height) * scale).rounded())
        } else {
            configuration.sourceRect = target.region.points
            configuration.width = Int(target.region.pixels.width)
            configuration.height = Int(target.region.pixels.height)
        }

        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        guard wholeDisplay else { return CapturedImage(image: image, scale: scale) }
        guard let part = image.cropping(to: target.region.pixels) else { throw CaptureError.displayGone }
        return CapturedImage(image: part, scale: scale)
    }
}
