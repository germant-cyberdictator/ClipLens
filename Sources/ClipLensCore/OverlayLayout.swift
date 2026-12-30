#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// A rectangle being dragged out in any direction, kept inside `bounds`.
public struct DragSelection: Equatable, Sendable {
    private let bounds: CGRect
    private let start: CGPoint
    private var end: CGPoint

    public init(start: CGPoint, bounds: CGRect) {
        self.bounds = bounds
        self.start = Self.clamp(start, to: bounds)
        end = self.start
    }

    public mutating func move(to point: CGPoint) {
        end = Self.clamp(point, to: bounds)
    }

    public var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
               width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    /// A plain click or a slip of the hand is not a selection.
    public var isDeliberate: Bool { rect.width >= 4 && rect.height >= 4 }

    private static func clamp(_ point: CGPoint, to bounds: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, bounds.minX), bounds.maxX),
                y: min(max(point.y, bounds.minY), bounds.maxY))
    }
}

/// Positions of the overlay's parts. Coordinates start at the bottom left.
public enum OverlayLayout {

    /// Everything in `bounds` outside `selection`: above, below, left, right.
    /// The four pieces never overlap, so a translucent fill stays even.
    public static func surroundings(of selection: CGRect, in bounds: CGRect) -> [CGRect] {
        [
            CGRect(x: bounds.minX, y: selection.maxY,
                   width: bounds.width, height: bounds.maxY - selection.maxY),
            CGRect(x: bounds.minX, y: bounds.minY,
                   width: bounds.width, height: selection.minY - bounds.minY),
            CGRect(x: bounds.minX, y: selection.minY,
                   width: selection.minX - bounds.minX, height: selection.height),
            CGRect(x: selection.maxX, y: selection.minY,
                   width: bounds.maxX - selection.maxX, height: selection.height),
        ]
    }

    /// Centers a label below the selection. When there is no room it goes
    /// above, and inside a selection that fills the whole height.
    public static func labelOrigin(size: CGSize, selection: CGRect, bounds: CGRect) -> CGPoint {
        let gap: CGFloat = 8
        var y = selection.minY - gap - size.height
        if y < bounds.minY + gap { y = selection.maxY + gap }
        if y + size.height > bounds.maxY - gap { y = selection.minY + gap }
        let x = min(max(selection.midX - size.width / 2, bounds.minX + gap),
                    bounds.maxX - gap - size.width)
        return CGPoint(x: x, y: y)
    }

    /// The display under the pointer. On the top edge of a display the
    /// pointer's y equals the frame's `maxY`, which `contains` would reject.
    public static func displayIndex(at point: CGPoint, frames: [CGRect]) -> Int? {
        frames.firstIndex {
            point.x >= $0.minX && point.x < $0.maxX && point.y > $0.minY && point.y <= $0.maxY
        }
    }
}
