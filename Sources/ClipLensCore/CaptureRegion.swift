#if canImport(CoreGraphics)
import CoreGraphics // On a Mac, Foundation alone knows CGRect but none of its members.
#endif
import Foundation

/// The part of a display to capture, snapped to whole pixels.
///
/// AppKit measures from the bottom left in points and spans all displays, so
/// a display left of or below the main one has a negative origin. Captured
/// images start at the top left of one display, in pixels.
public struct CaptureRegion: Equatable, Sendable {
    /// Position in the display's image, in pixels from its top left corner.
    public let pixels: CGRect
    /// The same area in points from the display's top left corner.
    public let points: CGRect
    /// Pixels per point.
    public let scale: CGFloat

    /// - Parameters:
    ///   - selection: The selected area in global AppKit coordinates.
    ///   - display: The display's frame in the same coordinates.
    ///
    /// Returns nil when no part of the selection is on the display.
    public init?(selection: CGRect, display: CGRect, scale: CGFloat) {
        let visible = selection.intersection(display)
        guard scale > 0, visible.width > 0, visible.height > 0 else { return nil }

        // Clamping matters even for the visible part: on displays far from
        // the origin, rounding errors can push an edge one pixel outside.
        let width = (display.width * scale).rounded()
        let height = (display.height * scale).rounded()
        let left = max(((visible.minX - display.minX) * scale).rounded(.down), 0)
        let right = min(((visible.maxX - display.minX) * scale).rounded(.up), width)
        let top = max(((display.maxY - visible.maxY) * scale).rounded(.down), 0)
        let bottom = min(((display.maxY - visible.minY) * scale).rounded(.up), height)
        guard right > left, bottom > top else { return nil }

        self.scale = scale
        pixels = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        points = CGRect(x: left / scale, y: top / scale,
                        width: (right - left) / scale, height: (bottom - top) / scale)
    }
}
