#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// How to prepare a capture so that Vision reads it reliably.
public struct RecognitionPlan: Equatable, Sendable {
    /// Text on a non-Retina display is only about ten pixels tall, which
    /// costs accuracy. Doubling the picture makes up for it.
    public let magnification: Int
    /// Vision tends to miss text touching the edge of a small picture, so
    /// tight selections get a margin in their own background color.
    public let margin: Int
    public let canvasWidth: Int
    public let canvasHeight: Int
    /// Smallest text to look for, as a fraction of the picture's height.
    /// Vision's own default of 1/32 skips body text in a tall selection.
    public let minimumTextHeight: Float

    /// - Parameters:
    ///   - width: Width of the capture in pixels.
    ///   - height: Height of the capture in pixels.
    ///   - displayScale: Pixels per point of the display it came from.
    public init(width: Int, height: Int, displayScale: CGFloat) {
        magnification = displayScale < 1.5 && width * height <= 4_000_000 ? 2 : 1
        margin = min(width, height) * magnification < 512 ? 24 : 0
        canvasWidth = width * magnification + margin * 2
        canvasHeight = height * magnification + margin * 2
        let sixPoints = 6 * Float(displayScale) * Float(magnification)
        minimumTextHeight = min(1 / 32, sixPoints / Float(max(canvasHeight, 1)))
    }

    public var needsCanvas: Bool { magnification > 1 || margin > 0 }
}

/// An opaque 8-bit color.
public struct PixelColor: Hashable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// The most common color along the edge of an area in an RGBA bitmap.
    ///
    /// - Parameters:
    ///   - x: Left edge of the area in pixels.
    ///   - y: Top edge of the area in pixels.
    public static func alongEdge(
        ofRGBA pixels: UnsafeRawBufferPointer, bytesPerRow: Int,
        x: Int, y: Int, width: Int, height: Int
    ) -> PixelColor? {
        guard x >= 0, y >= 0, width > 0, height > 0, (x + width) * 4 <= bytesPerRow,
              (y + height) * bytesPerRow <= pixels.count else { return nil }

        // Similar shades share a bucket, so antialiasing and gradients do
        // not split the background into many rare colors.
        var buckets: [PixelColor: (count: Int, color: PixelColor)] = [:]
        func sample(_ column: Int, _ row: Int) {
            let offset = row * bytesPerRow + column * 4
            let color = PixelColor(red: pixels[offset], green: pixels[offset + 1], blue: pixels[offset + 2])
            let key = PixelColor(red: color.red >> 4, green: color.green >> 4, blue: color.blue >> 4)
            buckets[key, default: (0, color)].count += 1
        }
        for column in x..<(x + width) {
            sample(column, y)
            sample(column, y + height - 1)
        }
        for row in y..<(y + height) {
            sample(x, row)
            sample(x + width - 1, row)
        }
        return buckets.values.max { $0.count < $1.count }?.color
    }
}
