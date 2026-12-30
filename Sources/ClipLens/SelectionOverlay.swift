import AppKit
import ClipLensCore
import CoreGraphics

/// Dims every display and lets the user drag out an area on one of them.
///
/// ClipLens is not the active app when its shortcut is pressed, and macOS is
/// free to refuse to activate it. So the overlay never needs that: its panels
/// come to the front and take the mouse while the app below stays active,
/// which also means that no focus has to be restored afterwards.
@MainActor
final class SelectionOverlay {

    var onSelect: (ScreenRegion) -> Void = { _ in }
    var onCancel: () -> Void = {}

    private var panels: [SelectionPanel] = []

    /// Returns false when no display is connected.
    func show(hint: String, showsSize: Bool) -> Bool {
        hide()
        let screens = NSScreen.screens
        let pointer = NSEvent.mouseLocation
        let current = OverlayLayout.displayIndex(at: pointer, frames: screens.map(\.frame)) ?? 0

        for (index, screen) in screens.enumerated() {
            guard let displayID = screen.displayID else { continue }
            let frame = screen.frame
            let scale = screen.backingScaleFactor
            let view = SelectionView(size: frame.size, hint: hint, showsSize: showsSize)
            view.onCancel = { [weak self] in self?.onCancel() }
            view.onSelect = { [weak self] rect in
                let selection = rect.offsetBy(dx: frame.minX, dy: frame.minY)
                if let region = CaptureRegion(selection: selection, display: frame, scale: scale) {
                    self?.onSelect(ScreenRegion(displayID: displayID, region: region))
                } else {
                    self?.onCancel()
                }
            }

            let panel = SelectionPanel(frame: frame, view: view)
            panels.append(panel)
            panel.orderFrontRegardless()
            if index == current {
                view.pointerMoved(to: CGPoint(x: pointer.x - frame.minX, y: pointer.y - frame.minY))
                panel.makeKey()
            }
        }
        return !panels.isEmpty
    }

    func hide() {
        guard !panels.isEmpty else { return }
        let hidden = panels
        panels = []
        for panel in hidden { panel.orderOut(nil) }
        NSCursor.arrow.set()
        // This may run inside one of their own event handlers. Release them
        // only after that has returned.
        DispatchQueue.main.async { withExtendedLifetime(hidden) {} }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

private final class SelectionPanel: NSPanel {

    init(frame: CGRect, view: NSView) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        animationBehavior = .none
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        // By default a panel disappears while its app is not active, and
        // ClipLens normally is not.
        hidesOnDeactivate = false
        contentView = view
        initialFirstResponder = view
    }

    /// Windows without a title bar refuse the keyboard unless told otherwise.
    override var canBecomeKey: Bool { true }
}

/// The dimmed area of one display.
///
/// Its parts are small layer-backed views that only move. Redrawing a whole
/// Retina display for every mouse movement would be far slower.
private final class SelectionView: NSView {

    var onSelect: (CGRect) -> Void = { _ in }
    var onCancel: () -> Void = {}

    private let shades = (0..<4).map { _ in filledView(.black.withAlphaComponent(0.3)) }
    /// Our own crosshair. macOS may keep showing the arrow over an app that
    /// is not active, and the lines make it obvious that a capture began.
    private let guides = (0..<2).map { _ in filledView(.white.withAlphaComponent(0.6)) }
    private let border = filledView(.clear)
    private let hintCaption = CaptionView(font: .systemFont(ofSize: 13, weight: .medium))
    private let sizeCaption = CaptionView(font: .monospacedDigitSystemFont(ofSize: 12, weight: .medium))
    private let showsSize: Bool

    /// Where the pointer is, or nil while it is on another display.
    private var pointer: CGPoint?
    private var drag: DragSelection?

    init(size: CGSize, hint: String, showsSize: Bool) {
        self.showsSize = showsSize
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        border.layer?.borderColor = NSColor.white.cgColor
        border.layer?.borderWidth = 1.5
        for part in shades + guides + [border, hintCaption, sizeCaption] { addSubview(part) }

        hintCaption.text = hint
        hintCaption.setFrameOrigin(CGPoint(x: (bounds.midX - hintCaption.frame.width / 2).rounded(), y: 120))
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Pointer

    func pointerMoved(to point: CGPoint?) {
        pointer = point
        if point != nil { NSCursor.crosshair.set() }
        update()
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func mouseEntered(with event: NSEvent) { pointerMoved(to: location(of: event)) }
    override func mouseMoved(with event: NSEvent) { pointerMoved(to: location(of: event)) }
    override func mouseExited(with event: NSEvent) { pointerMoved(to: nil) }

    // MARK: - Dragging

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    override func mouseDown(with event: NSEvent) { beginDrag(event) }
    override func mouseDragged(with event: NSEvent) { continueDrag(event) }
    override func mouseUp(with event: NSEvent) { endDrag(event) }

    /// Control is part of the standard shortcut and may still be held down
    /// when dragging starts. macOS can report that as a right click.
    override func rightMouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { beginDrag(event) } else { onCancel() }
    }
    override func rightMouseDragged(with event: NSEvent) { continueDrag(event) }
    override func rightMouseUp(with event: NSEvent) { endDrag(event) }

    private func beginDrag(_ event: NSEvent) {
        drag = DragSelection(start: location(of: event), bounds: bounds)
        update()
    }

    private func continueDrag(_ event: NSEvent) {
        drag?.move(to: location(of: event))
        update()
    }

    private func endDrag(_ event: NSEvent) {
        guard var drag else { return }
        drag.move(to: location(of: event))
        self.drag = nil
        if drag.isDeliberate { onSelect(drag.rect) } else { onCancel() }
    }

    private func location(of event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    // MARK: - Keyboard

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) { handleKey(event) }

    /// Keeps ⌘Q and the like away from ClipLens during a selection.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        handleKey(event)
        return true
    }

    private func handleKey(_ event: NSEvent) {
        if UInt32(event.keyCode) == Shortcut.escape.keyCode { onCancel() }
    }

    // MARK: - Layout

    private func update() {
        // Before the drag starts, an empty selection in the top left corner
        // leaves everything shaded.
        let selection = drag?.rect ?? CGRect(x: bounds.minX, y: bounds.maxY, width: 0, height: 0)
        for (shade, frame) in zip(shades, OverlayLayout.surroundings(of: selection, in: bounds)) {
            shade.frame = frame
        }
        border.isHidden = drag == nil
        border.frame = selection.insetBy(dx: -1.5, dy: -1.5)

        let isWaiting = drag == nil && pointer != nil
        hintCaption.isHidden = !isWaiting
        for guide in guides { guide.isHidden = !isWaiting }
        if let pointer {
            guides[0].frame = CGRect(x: pointer.x.rounded(.down), y: bounds.minY, width: 1, height: bounds.height)
            guides[1].frame = CGRect(x: bounds.minX, y: pointer.y.rounded(.down), width: bounds.width, height: 1)
        }

        sizeCaption.isHidden = !showsSize || drag?.isDeliberate != true
        if !sizeCaption.isHidden {
            sizeCaption.text = "\(Int(selection.width)) × \(Int(selection.height))"
            sizeCaption.setFrameOrigin(OverlayLayout.labelOrigin(
                size: sizeCaption.frame.size, selection: selection, bounds: bounds))
        }
    }
}

@MainActor
private func filledView(_ color: NSColor) -> NSView {
    let view = NSView(frame: .zero)
    view.wantsLayer = true
    view.layer?.backgroundColor = color.cgColor
    return view
}

/// White text on a dark background, readable on top of anything.
private final class CaptionView: NSView {
    private let label = NSTextField(labelWithString: "")

    init(font: NSFont) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        layer?.cornerRadius = 6
        label.font = font
        label.textColor = .white
        label.setFrameOrigin(CGPoint(x: 9, y: 5))
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            label.sizeToFit()
            setFrameSize(CGSize(width: label.frame.width + 18, height: label.frame.height + 10))
        }
    }
}
