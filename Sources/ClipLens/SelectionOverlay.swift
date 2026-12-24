import Foundation
import AppKit
import ClipLensCore

/// One overlay window per display, shown while the user drags a
/// selection. Draws a subtle dim outside the selection, a refined
/// border inside it, and (optionally) the current dimensions.
///
/// A thin visible tint makes the entire drag surface hit-testable.
/// The coordinator restores the previous application after dismissal.
public final class SelectionOverlay: NSWindow {

    /// Called once when the user releases the mouse with a non-empty
    /// selection, in the window's local coordinate space.
    public var onSelection: ((PointRect) -> Void)?
    /// Called when the user presses Escape or releases with an
    /// empty selection.
    public var onCancel: (() -> Void)?
    /// Called when the user presses the mouse down to start a drag.
    /// Diagnostic only; carries no coordinates.
    public var onMouseDown: (() -> Void)?

    private let showDimensions: Bool
    private var startPoint: CGPoint?
    private var currentRect: CGRect?

    private lazy var view: SelectionView = {
        let view = SelectionView(frame: CGRect(origin: .zero, size: frame.size))
        view.autoresizingMask = [.width, .height]
        view.onCancel = { [weak self] in self?.finishCancelled() }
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
        backgroundColor = NSColor.black.withAlphaComponent(0.025)
        ignoresMouseEvents = false
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        contentView = view
    }

    /// Borderless windows do not become key by default, which would
    /// swallow Escape. Allow it so `keyDown` receives the event.
    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    /// Set the first responder only once the window is actually key.
    /// Calling `makeFirstResponder` in `init` (before ordering) is
    /// unreliable and left Escape handling dead on some launches.
    public override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        if isKeyWindow {
            makeFirstResponder(view)
        }
    }

    public override func makeKey() {
        super.makeKey()
        if isKeyWindow {
            makeFirstResponder(view)
        }
    }

    // MARK: - Drag lifecycle

    private func beginDrag(at point: CGPoint) {
        startPoint = point
        currentRect = CGRect(origin: point, size: .zero)
        view.setSelection(nil, showDimensions: showDimensions)
        onMouseDown?()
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

    var onCancel: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }

    var onMouseDown: ((CGPoint) -> Void)?
    var onMouseDragged: ((CGPoint) -> Void)?
    var onMouseUp: ((CGPoint) -> Void)?

    private var selection: CGRect?
    private var showDimensions = true

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func mouseDown(with event: NSEvent) {
        onMouseDown?(convert(event.locationInWindow, from: nil))
    }

    override func mouseDragged(with event: NSEvent) {
        onMouseDragged?(convert(event.locationInWindow, from: nil))
    }

    override func mouseUp(with event: NSEvent) {
        onMouseUp?(convert(event.locationInWindow, from: nil))
    }

    override func rightMouseDown(with event: NSEvent) {
        onCancel?()
    }

    func setSelection(_ rect: CGRect?, showDimensions: Bool) {
        selection = rect
        self.showDimensions = showDimensions
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let selection, !selection.isEmpty else {
            NSColor.black.withAlphaComponent(0.12).setFill()
            bounds.fill()
            return
        }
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
