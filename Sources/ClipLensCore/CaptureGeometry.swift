import Foundation

/// Pure geometry for turning a selection made in a window's local
/// coordinate space into a pixel crop of a captured display image.
///
/// This is the part most likely to go wrong on multi-monitor Retina
/// setups, so it lives in the testable core. All inputs are plain
/// `Double` values; the AppKit layer converts `CGRect`/`CGSize` to
/// `PointRect` before calling in.
public enum CaptureGeometry {

    /// One display's bounds in global AppKit coordinates (bottom-left
    /// origin, points) plus its backing scale factor.
    public struct DisplayInfo: Sendable, Equatable {
        public let bounds: PointRect
        public let backingScaleFactor: CGFloatLike

        public init(bounds: PointRect, backingScaleFactor: CGFloatLike) {
            self.bounds = bounds
            self.backingScaleFactor = backingScaleFactor
        }
    }

    /// Result of mapping a window-local selection to display pixels.
    public struct PixelCrop: Sendable, Equatable {
        /// Pixel-space origin, top-left of the display image.
        public let originX: Int
        public let originY: Int
        /// Pixel-space size, clamped to the display image bounds.
        public let width: Int
        public let height: Int
        public let scaleFactor: CGFloatLike

        public var isValid: Bool { width > 0 && height > 0 }
    }

    /// Convert a selection given in a window's local coordinates into
    /// a pixel crop within `display`'s captured image.
    ///
    /// - `windowFrame`: the window's frame in global AppKit coordinates.
    /// - `selection`: the rectangle in window-local coordinates
    ///   (bottom-left origin, points).
    /// - `display`: the display the window belongs to.
    /// - `imagePixelSize`: pixel dimensions of the captured image.
    public static func pixelCrop(
        windowFrame: PointRect,
        selection: PointRect,
        display: DisplayInfo,
        imagePixelSize: (width: CGFloatLike, height: CGFloatLike)
    ) -> PixelCrop? {
        guard !selection.isEmpty, display.backingScaleFactor > 0 else { return nil }

        // Selection in global AppKit coordinates (bottom-left origin).
        let global = PointRect(
            x: windowFrame.x + selection.x,
            y: windowFrame.y + selection.y,
            width: selection.width,
            height: selection.height
        )

        // Relative to the display's origin, in points.
        let relX = global.x - display.bounds.x
        let relY = global.y - display.bounds.y

        // AppKit Y grows upward; captured image rows grow downward.
        let relYFromTop = display.bounds.height - relY - global.height

        let scale = display.backingScaleFactor
        var originX = Int((relX * scale).rounded())
        var originY = Int((relYFromTop * scale).rounded())
        var width = Int((global.width * scale).rounded())
        var height = Int((global.height * scale).rounded())

        // Clamp to the image so a selection hanging off the edge
        // (e.g. a second monitor's overlay) never yields a bad crop.
        originX = max(0, min(originX, Int(imagePixelSize.width) - 1))
        originY = max(0, min(originY, Int(imagePixelSize.height) - 1))
        width = max(0, min(width, Int(imagePixelSize.width) - originX))
        height = max(0, min(height, Int(imagePixelSize.height) - originY))

        guard width > 0, height > 0 else { return nil }
        return PixelCrop(originX: originX, originY: originY,
                         width: width, height: height, scaleFactor: scale)
    }

    /// The display that contains the most of `rect` (by area).
    /// Falls back to the first display when none intersect.
    public static func displayContainingMost(
        _ rect: PointRect,
        of displays: [DisplayInfo]
    ) -> DisplayInfo? {
        guard !displays.isEmpty else { return nil }
        var best: (display: DisplayInfo, area: CGFloatLike)?
        for display in displays {
            let overlapX = max(0, min(rect.maxX, display.bounds.maxX) - max(rect.minX, display.bounds.minX))
            let overlapY = max(0, min(rect.maxY, display.bounds.maxY) - max(rect.minY, display.bounds.minY))
            let area = overlapX * overlapY
            if area > 0 && (best == nil || area > best!.area) {
                best = (display, area)
            }
        }
        return best?.display ?? displays.first
    }
}
