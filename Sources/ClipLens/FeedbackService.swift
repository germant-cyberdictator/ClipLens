import AppKit
import ClipLensCore
import CoreGraphics

/// Shows a short message near the bottom of the screen. It takes neither
/// focus nor clicks, so work goes on underneath.
@MainActor
final class FeedbackService {
    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?

    /// - Parameter duration: How long to show the message, or nil to leave it
    ///   until the next one.
    func show(_ message: String, symbol: String, for duration: Duration?) {
        hide()
        let panel = makePanel(message, symbol: symbol)
        self.panel = panel
        panel.orderFrontRegardless()
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])

        guard let duration else { return }
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: duration)
            if !Task.isCancelled { self?.hide() }
        }
    }

    func hide() {
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func makePanel(_ message: String, symbol: String) -> NSPanel {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        icon.contentTintColor = .secondaryLabelColor

        let label = NSTextField(wrappingLabelWithString: message)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.preferredMaxLayoutWidth = 380

        let stack = NSStackView(views: [icon, label])
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 11, left: 14, bottom: 11, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 11
        background.layer?.masksToBounds = true
        background.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor),
            stack.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])

        let panel = NSPanel(contentRect: frame(for: stack.fittingSize), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = background
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.animationBehavior = .none
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        // Without this the message would vanish at once: ClipLens is not the
        // active app after a capture.
        panel.hidesOnDeactivate = false
        return panel
    }

    /// Centered above the Dock on the display the pointer is on, which is
    /// where the selection was made.
    private func frame(for size: CGSize) -> CGRect {
        let screens = NSScreen.screens
        let index = OverlayLayout.displayIndex(at: NSEvent.mouseLocation, frames: screens.map(\.frame))
        let area = (index.map { screens[$0] } ?? NSScreen.main)?.visibleFrame ?? .zero
        return CGRect(x: (area.midX - size.width / 2).rounded(), y: area.minY + 48,
                      width: size.width.rounded(.up), height: size.height.rounded(.up))
    }
}
