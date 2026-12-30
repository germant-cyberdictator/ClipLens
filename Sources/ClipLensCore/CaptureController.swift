import Foundation

/// What just happened, for the menu and the on-screen notice.
public enum CaptureEvent: Equatable, Sendable {
    case selecting
    case needsPermission
    case noDisplay
    case cancelled
    case reading
    /// Reading takes long enough that silence would look like a failure.
    case stillReading
    case copied(characters: Int, timing: CaptureTiming)
    case nothingFound
    case failed(String)

    public var message: String {
        switch self {
        case .selecting: return "Waiting for a selection"
        case .needsPermission: return "Screen Recording access is off"
        case .noDisplay: return "No display is available"
        case .cancelled: return "Capture cancelled"
        case .reading, .stillReading: return "Reading text…"
        case .copied(let count, _): return count == 1 ? "Copied 1 character" : "Copied \(count) characters"
        case .nothingFound: return "No text found"
        case .failed(let reason): return reason
        }
    }
}

/// How long the two slow parts of a capture took.
public struct CaptureTiming: Equatable, Sendable {
    public var capture: Duration
    public var recognition: Duration

    public init(capture: Duration, recognition: Duration) {
        self.capture = capture
        self.recognition = recognition
    }

    public var total: Duration { capture + recognition }
}

extension Duration {
    public var milliseconds: Int {
        Int(components.seconds) * 1000 + Int(components.attoseconds / 1_000_000_000_000_000)
    }
}

/// Thrown by a capture when macOS does not let ClipLens see the screen.
public struct ScreenAccessDenied: Error {
    public init() {}
}

/// Takes one capture from the shortcut to the clipboard.
///
/// Two rules make the shortcut dependable:
///
/// - A request always brings up the selection. There is no busy state that
///   ignores a key press, not even while the last capture is still being read.
/// - Nothing can block the next capture. A step that hangs is abandoned after
///   a while, and a new selection replaces one that is still being read, so
///   two captures never overlap.
@MainActor
public final class CaptureController<Region: Sendable, Image> {

    /// The parts that depend on the operating system.
    public struct Platform {
        public var isPermitted: @MainActor () -> Bool
        /// Shows the selection, or brings a visible one back to the front.
        /// Returns false when there is no display to show it on.
        public var showSelection: @MainActor (OutputMode) -> Bool
        public var hideSelection: @MainActor () -> Void
        public var capture: @MainActor (Region) async throws -> Image
        /// Returns an empty string when the image contains no text.
        public var recognize: @MainActor (Image, OutputMode) async throws -> String
        public var copy: @MainActor (String) -> Bool
        public var report: @MainActor (CaptureEvent) -> Void

        public init(
            isPermitted: @escaping @MainActor () -> Bool,
            showSelection: @escaping @MainActor (OutputMode) -> Bool,
            hideSelection: @escaping @MainActor () -> Void,
            capture: @escaping @MainActor (Region) async throws -> Image,
            recognize: @escaping @MainActor (Image, OutputMode) async throws -> String,
            copy: @escaping @MainActor (String) -> Bool,
            report: @escaping @MainActor (CaptureEvent) -> Void
        ) {
            self.isPermitted = isPermitted
            self.showSelection = showSelection
            self.hideSelection = hideSelection
            self.capture = capture
            self.recognize = recognize
            self.copy = copy
            self.report = report
        }
    }

    public struct Limits: Sendable {
        /// When to mention that reading is still going on.
        public var notice = Duration.milliseconds(1200)
        public var capture = Duration.seconds(8)
        /// Generous: after a macOS update, Vision prepares its models first.
        public var recognition = Duration.seconds(60)

        public init() {}
    }

    public private(set) var isSelecting = false
    public var isReading: Bool { work != nil }

    private let platform: Platform
    private let limits: Limits
    private var mode = OutputMode.original
    /// Identifies the capture being read. Results of any other are ignored.
    private var current = 0
    private var work: Task<Void, Never>?
    private var notice: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?

    public init(platform: Platform, limits: Limits = Limits()) {
        self.platform = platform
        self.limits = limits
    }

    // MARK: - Selecting

    /// Starts a capture. During a selection this shows it again, which also
    /// recovers one that got lost behind something else.
    public func request(_ mode: OutputMode) {
        guard platform.isPermitted() else {
            endSelection()
            platform.report(.needsPermission)
            return
        }
        self.mode = mode
        isSelecting = platform.showSelection(mode)
        platform.report(isSelecting ? .selecting : .noDisplay)
    }

    /// Lays the selection out again after displays were added or removed.
    public func displaysChanged() {
        if isSelecting { request(mode) }
    }

    public func cancelSelection() {
        guard isSelecting else { return }
        endSelection()
        platform.report(.cancelled)
    }

    public func select(_ region: Region) {
        guard isSelecting else { return }
        endSelection()
        read(region)
    }

    private func endSelection() {
        isSelecting = false
        platform.hideSelection()
    }

    // MARK: - Reading

    private func read(_ region: Region) {
        stopReading()
        let id = current
        let mode = mode
        platform.report(.reading)

        work = Task { [weak self, platform, limits] in
            let clock = ContinuousClock()
            let started = clock.now
            do {
                let image = try await platform.capture(region)
                let captured = clock.now
                self?.watch(id, limit: limits.recognition, message: "Reading the text took too long.")
                let text = try await platform.recognize(image, mode)
                self?.copy(text, of: id, timing: CaptureTiming(
                    capture: started.duration(to: captured), recognition: captured.duration(to: clock.now)))
            } catch is ScreenAccessDenied {
                self?.finish(id, .needsPermission)
            } catch {
                self?.finish(id, .failed(error.localizedDescription))
            }
        }
        notice = Task { [weak self, limits] in
            try? await Task.sleep(for: limits.notice)
            guard !Task.isCancelled, let self, self.current == id else { return }
            self.platform.report(.stillReading)
        }
        watch(id, limit: limits.capture, message: "macOS did not deliver a picture of the screen.")
    }

    /// Gives up on a step that never returns. Cancelling the task is not
    /// enough, because a hung system call does not react to that.
    private func watch(_ id: Int, limit: Duration, message: String) {
        guard id == current else { return }
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: limit)
            guard !Task.isCancelled else { return }
            self?.finish(id, .failed(message))
        }
    }

    private func copy(_ text: String, of id: Int, timing: CaptureTiming) {
        guard id == current else { return }
        if text.allSatisfy(\.isWhitespace) {
            finish(id, .nothingFound)
        } else if platform.copy(text) {
            finish(id, .copied(characters: text.count, timing: timing))
        } else {
            finish(id, .failed("The clipboard did not accept the text."))
        }
    }

    private func finish(_ id: Int, _ event: CaptureEvent) {
        guard id == current else { return }
        stopReading()
        platform.report(event)
    }

    /// Ends the capture being read, if any. Whatever it still returns no
    /// longer matches `current` and never reaches the clipboard.
    private func stopReading() {
        current += 1
        work?.cancel()
        work = nil
        notice?.cancel()
        notice = nil
        watchdog?.cancel()
        watchdog = nil
    }
}
