import Foundation

/// How recognized text should be presented on the clipboard.
///
/// The three modes map directly onto the menu-bar items and the
/// Settings picker. `original` keeps Vision's line structure,
/// `paragraph` collapses everything into one line, and `code`
/// preserves indentation and disables language correction upstream.
public enum OutputMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case original
    case paragraph
    case code

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .original: return "Original Formatting"
        case .paragraph: return "Plain Text / Single Paragraph"
        case .code: return "Code and Terminal"
        }
    }

    public var symbolName: String {
        switch self {
        case .original: return "text.line.start"
        case .paragraph: return "text.justify"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }

    /// Whether this mode wants language correction turned off.
    /// Code and terminal captures must keep characters exactly as seen.
    public var disablesLanguageCorrection: Bool { self == .code }
}

/// A single line of recognized text together with its geometry in the
/// captured image's normalized coordinate space (origin at the bottom
/// left, values in 0...1 — the Vision `boundingBox` convention).
///
/// This type is platform-independent on purpose: `TextFormatter` works
/// on these values so it can be unit-tested without Vision.
public struct RecognizedLine: Sendable, Equatable {
    public let text: String
    /// Normalized bounding box, origin bottom-left.
    public let boundingBox: NormalizedRect

    public init(text: String, boundingBox: NormalizedRect) {
        self.text = text
        self.boundingBox = boundingBox
    }

    /// Center of the line, used to reconstruct top-to-bottom reading
    /// order regardless of the order Vision returned the results in.
    public var centerY: CGFloatLike { boundingBox.midY }
    public var minY: CGFloatLike { boundingBox.minY }
}

/// A rectangle in normalized coordinates (origin bottom-left, 0...1).
/// Used instead of `CGRect` so the core library does not depend on
/// CoreGraphics and can be tested on Linux.
public struct NormalizedRect: Sendable, Equatable {
    public let x: CGFloatLike
    public let y: CGFloatLike
    public let width: CGFloatLike
    public let height: CGFloatLike

    public init(x: CGFloatLike, y: CGFloatLike, width: CGFloatLike, height: CGFloatLike) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: CGFloatLike { x }
    public var minY: CGFloatLike { y }
    public var maxX: CGFloatLike { x + width }
    public var maxY: CGFloatLike { y + height }
    public var midX: CGFloatLike { x + width / 2 }
    public var midY: CGFloatLike { y + height / 2 }
    public var isEmpty: Bool { width <= 0 || height <= 0 }
}

/// Platform-independent stand-in for `CGFloat`, so the core module
/// compiles with plain Foundation on any platform.
public typealias CGFloatLike = Double

/// A plain axis-aligned rectangle in points, used for selection
/// geometry. Kept separate from `CGRect` for the same reason as
/// `NormalizedRect`.
public struct PointRect: Sendable, Equatable {
    public var x: CGFloatLike
    public var y: CGFloatLike
    public var width: CGFloatLike
    public var height: CGFloatLike

    public init(x: CGFloatLike, y: CGFloatLike, width: CGFloatLike, height: CGFloatLike) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(originX: CGFloatLike, originY: CGFloatLike, sizeWidth: CGFloatLike, sizeHeight: CGFloatLike) {
        self.init(x: originX, y: originY, width: sizeWidth, height: sizeHeight)
    }

    public var origin: (x: CGFloatLike, y: CGFloatLike) { (x, y) }
    public var size: (width: CGFloatLike, height: CGFloatLike) { (width, height) }

    public var minX: CGFloatLike { x }
    public var minY: CGFloatLike { y }
    public var maxX: CGFloatLike { x + width }
    public var maxY: CGFloatLike { y + height }
    public var midX: CGFloatLike { x + width / 2 }
    public var midY: CGFloatLike { y + height / 2 }

    public var isEmpty: Bool { width <= 0 || height <= 0 }

    /// Normalize a drag defined by a start and a current point so the
    /// rectangle always has positive size, whatever direction the user
    /// dragged in.
    public static func fromDrag(from start: (x: CGFloatLike, y: CGFloatLike),
                                 to end: (x: CGFloatLike, y: CGFloatLike)) -> PointRect {
        PointRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }

    /// Convert a rectangle expressed in one coordinate space to another
    /// by flipping the Y axis. AppKit windows use a bottom-left origin;
    /// screen-space capture math (and CGImage pixel rows) uses top-left.
    public static func flippedY(_ rect: PointRect, within height: CGFloatLike) -> PointRect {
        PointRect(x: rect.x, y: height - rect.y - rect.height,
                  width: rect.width, height: rect.height)
    }
}
