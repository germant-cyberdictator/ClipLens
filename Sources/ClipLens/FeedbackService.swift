import Foundation
import AppKit

/// Quiet, non-blocking confirmations: a small floating pill that
/// fades after about a second. Never steals focus, never opens a
/// window, never blocks the return to the previous app.
@MainActor public final class FeedbackService {

    private var pillWindow: NSPanel?
    private var dismissTask: Task<Void, Never>?

    public init() {}

    /// Show "Copied N characters" for about one second.
    public func showCopied(characterCount: Int) {
        let text = characterCount == 1
            ? "Copied 1 character"
            : "Copied \(characterCount) characters"
        show(message: text, symbol: "checkmark.circle.fill")
    }

    func showShortcut(_ name: String) { show(message: "Shortcut saved · " + name, symbol: "keyboard") }

    public func showFailure(_ message: String) {
        show(message: message, symbol: "exclamationmark.triangle.fill")
    }

    private func show(message: String, symbol: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.dismissTask?.cancel()
            self.pillWindow?.orderOut(nil)

            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 280, height: 40),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false
            )
            panel.level = .statusBar
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

            let container = NSVisualEffectView()
            container.material = .hudWindow
            container.state = .active
            container.wantsLayer = true
            container.layer?.cornerRadius = 10
            container.layer?.masksToBounds = true
            container.autoresizingMask = [.width, .height]

            let stack = NSStackView()
            stack.orientation = .horizontal
            // No alignment is set: the stack is pinned to the
            // container's edges below, so its subviews fill the pill.
            stack.spacing = 8
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)

            let symbolImage = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
            let symbolView = NSImageView()
            symbolView.image = symbolImage
            symbolView.contentTintColor = .white

            let label = NSTextField(labelWithString: message)
            label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
            label.textColor = .white
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            stack.addArrangedSubview(symbolView)
            stack.addArrangedSubview(label)
            container.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                stack.topAnchor.constraint(equalTo: container.topAnchor),
                stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])

            panel.contentView = container
            // Center near the bottom of the main screen.
            if let main = NSScreen.main {
                let frame = NSRect(
                    x: main.frame.midX - 140,
                    y: main.frame.minY + 60,
                    width: 280, height: 40
                )
                panel.setFrame(frame, display: false)
            }
            panel.orderFrontRegardless()

            self.pillWindow = panel
            self.dismissTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: symbol == "checkmark.circle.fill" ? 1_000_000_000 : 4_000_000_000)
                guard !Task.isCancelled else { return }
                self?.dismissTask = nil
                self?.pillWindow?.orderOut(nil)
                self?.pillWindow = nil
            }
        }
    }
}
