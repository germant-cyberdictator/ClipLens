import Foundation
import AppKit
import ClipLensCore

/// One overlay window per display, shown while the user drags a
/// selection. Draws a subtle dim outside the selection, a refined
/// border inside it, and (optionally) the current dimensions.
///
/// The overlay is borderless, non-activating, ignores mouse events
/// except its own view, and never becomes key — so the previously
/// focused app keeps focus throughout.
public final class SelectionOverlay: NSWindow {

    /// Called once when the user releases the mouse with a non-empty
    /// selection, in the window's local coordinate space.
    public var onSelection: ((PointRect) -> Void)?
    /// Called when the user presses Escape or releases with an
    /// empty selection.
    public var onCancel: (() -> Void)?

    private let showDimensions: Bool
    private var startPoint: CGPoint?
    private var currentRect: CGRect?

    private lazy var view: SelectionView = {
        let view = SelectionView()
        view.onMouseDown = { [weak self] point in self?.beginDrag(at: point) }
        view.onMouseDragged = { [weak self] point in self?.updateDrag(to: point) }
        view.onMouseUp = { [weak self] point in self?.endDrag(at: point) }
        return view
    }()

    public init(frame: CGRect, showDimensions: Bool) {
        self.showDimensions = showDimensions
        super.init(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = false
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        contentView = view
    }

    /// Borderless windows do not become key by default, which would
    /// swallow Escape. Allow it so `keyDown` receives the event.
    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    // MARK: - Drag lifecycle

    private func beginDrag(at point: CGPoint) {
        startPoint = point
        currentRect = CGRect(origin: point, size: .zero)
        view.setSelection(nil, showDimensions: showDimensions)
    }

    private func updateDrag(to point: CGPoint) {
        guard let start = startPoint else { return }
        currentRect = CGRect(
            x: min(start.x, point.x), y: min(start.y, point.y),
            width: abs(point.x - start.x), height: abs(point.y - start.y)
        )
        view.setSelection(currentRect, showDimensions: showDimensions)
    }

    private func endDrag(at point: CGPoint) {
        updateDrag(to: point)
        guard let rect = currentRect, !rect.isEmpty else {
            finishCancelled()
            return
        }
        let selection = PointRect(x: rect.origin.x, y: rect.origin.y,
                                 width: rect.width, height: rect.height)
        finish()
        onSelection?(selection)
    }

    private func finishCancelled() {
        finish()
        onCancel?()
    }

    private func finish() {
        startPoint = nil
        currentRect = nil
        view.setSelection(nil, showDimensions: showDimensions)
    }

    /// Handle Escape anywhere while the overlay is up.
    public override func keyDown(with event: NSEvent) {
        if event.keyCode == 0x35 { // kVK_Escape
            finishCancelled()
        } else {
            super.keyDown(with: event)
        }
    }

    /// Hide all overlays and cancel any in-progress drag.
    public func dismiss() {
        finishCancelled()
    }
}

/// The overlay's drawing view. It captures mouse events in its own
/// local coordinate space and forwards them to the overlay.
private final class SelectionView: NSView {

    var onMouseDown: ((CGPoint) -> Void)?
    var onMouseDragged: ((CGPoint) -> Void)?
    var onMouseUp: ((CGPoint) -> Void)?

    private var selection: CGRect?
    private var showDimensions = true

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func mouseDown(with event: NSEvent) {
        onMouseDown?(convert(event.locationInWindow, to: self))
    }

    override func mouseDragged(with event: NSEvent) {
        onMouseDragged?(convert(event.locationInWindow, to: self))
    }

    override func mouseUp(with event: NSEvent) {
        onMouseUp?(convert(event.locationInWindow, to: self))
    }

    override func rightMouseDown(with event: NSEvent) {
        // Right-click cancels, same as Escape.
        onMouseUp?(convert(event.locationInWindow, to: self))
    }

    func setSelection(_ rect: CGRect?, showDimensions: Bool) {
        selection = rect
        self.showDimensions = showDimensions
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let selection, !selection.isEmpty else { return }
        // Dim everything outside the selection by filling the full
        // bounds and punching out the selection with an even-odd fill.
        let dim = NSColor.black.withAlphaComponent(0.25)
        let outside = NSBezierPath(rect: bounds)
        outside.append(NSBezierPath(rect: selection))
        dim.setFill()
        outside.windingRule = .evenOdd
        outside.fill()

        // Crisp border with a soft outer glow for legibility.
        let border = NSBezierPath(rect: selection)
        NSColor.white.withAlphaComponent(0.9).setStroke()
        border.lineWidth = 1.5
        border.stroke()

        if showDimensions {
            let label = "\(Int(selection.width)) × \(Int(selection.height))"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.white,
            ]
            let textSize = (label as NSString).size(withAttributes: attributes)
            let labelRect = CGRect(
                x: selection.midX - textSize.width / 2 - 6,
                y: selection.maxY + 8,
                width: textSize.width + 12,
                height: textSize.height + 8
            )
            NSColor.black.withAlphaComponent(0.55).setFill()
            NSBezierPath(roundedRect: labelRect, xRadius: 4, yRadius: 4).fill()
            let textRect = CGRect(
                x: labelRect.minX + 6, y: labelRect.minY + 4,
                width: textSize.width, height: textSize.height
            )
            (label as NSString).draw(in: textRect, withAttributes: attributes)
        }
    }
}
