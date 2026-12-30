import XCTest
@testable import ClipLensCore

/// Stands in for macOS: a selection, a screen, Vision and a clipboard, each
/// of which can be told to misbehave.
@MainActor
private final class FakeMac {
    var isPermitted = true
    var hasDisplay = true
    var clipboardWorks = true

    private(set) var isSelectionVisible = false
    private(set) var timesShown = 0
    private(set) var clipboard = "what was there before"
    private(set) var events: [CaptureEvent] = []

    var capture: @MainActor (Int) async throws -> Int = { $0 }
    var recognize: @MainActor (Int) async throws -> String = { "text \($0)" }

    private(set) var controller: CaptureController<Int, Int>!

    /// The closures keep this object alive on purpose: a call that hangs may
    /// return long after its test has finished.
    init(limits: CaptureController<Int, Int>.Limits = .init()) {
        controller = CaptureController(platform: .init(
            isPermitted: { self.isPermitted },
            showSelection: { _ in
                self.timesShown += 1
                self.isSelectionVisible = self.hasDisplay
                return self.hasDisplay
            },
            hideSelection: { self.isSelectionVisible = false },
            capture: { try await self.capture($0) },
            recognize: { image, _ in try await self.recognize(image) },
            copy: { text in
                if self.clipboardWorks { self.clipboard = text }
                return self.clipboardWorks
            },
            report: { self.events.append($0) }
        ), limits: limits)
    }

    /// What happened, without the timing that differs from run to run.
    var story: [String] {
        events.map { event in
            if case .copied = event { return event.message }
            return "\(event)"
        }
    }

    func waitUntil(_ what: String, _ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<2000 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        XCTFail("Timed out waiting until \(what). Events: \(story)", file: file, line: line)
    }
}

/// Never returns and ignores cancellation, like a system call that hangs.
@MainActor private var hungCalls: [CheckedContinuation<Void, Never>] = []
@MainActor private func hang() async { await withCheckedContinuation { hungCalls.append($0) } }

private struct Broken: LocalizedError { var errorDescription: String? { "It broke." } }

final class CaptureControllerTests: XCTestCase {

    /// Gives up after half a second, which is quick for a test and still
    /// leaves a busy machine enough time for the steps that do not hang.
    @MainActor private func quick(_ limit: Duration = .milliseconds(500)) -> CaptureController<Int, Int>.Limits {
        var limits = CaptureController<Int, Int>.Limits()
        limits.notice = .milliseconds(20)
        limits.capture = limit
        limits.recognition = limit
        return limits
    }

    @MainActor func testShortcutToClipboard() async {
        let mac = FakeMac()
        mac.controller.request(.original)
        XCTAssertTrue(mac.isSelectionVisible)
        mac.controller.select(1)
        XCTAssertFalse(mac.isSelectionVisible, "the selection must be gone before the screen is captured")
        await mac.waitUntil("copied") { mac.clipboard == "text 1" }
        XCTAssertEqual(mac.story, ["selecting", "reading", "Copied 6 characters"])
        XCTAssertFalse(mac.controller.isReading)
    }

    // MARK: - The shortcut always works

    @MainActor func testPressingAgainShowsTheSelectionAgain() {
        let mac = FakeMac()
        for press in 1...5 {
            mac.controller.request(.original)
            XCTAssertTrue(mac.isSelectionVisible)
            XCTAssertEqual(mac.timesShown, press)
        }
    }

    @MainActor func testPressWhileReadingIsNotIgnored() async {
        // Version 1.0 silently dropped every press until reading finished.
        let mac = FakeMac()
        var finish: CheckedContinuation<Void, Never>?
        mac.recognize = { image in
            await withCheckedContinuation { finish = $0 }
            return "text \(image)"
        }
        mac.controller.request(.original)
        mac.controller.select(1)
        await mac.waitUntil("reading") { finish != nil }

        mac.controller.request(.original)
        XCTAssertTrue(mac.isSelectionVisible, "the press must show the selection at once")

        finish?.resume()
        await mac.waitUntil("copied") { mac.clipboard == "text 1" }
        XCTAssertTrue(mac.isSelectionVisible, "a finished capture leaves the next selection alone")
    }

    @MainActor func testShortcutWorksWhileTheScreenCaptureHangs() async {
        let mac = FakeMac(limits: quick())
        mac.capture = { _ in await hang(); return 0 }
        mac.controller.request(.original)
        mac.controller.select(1)

        mac.controller.request(.original)
        XCTAssertTrue(mac.isSelectionVisible)

        await mac.waitUntil("given up") { mac.events.contains(.failed("macOS did not deliver a picture of the screen.")) }
        XCTAssertFalse(mac.controller.isReading)
        XCTAssertEqual(mac.clipboard, "what was there before")

        mac.capture = { $0 }
        mac.controller.select(2)
        await mac.waitUntil("copied") { mac.clipboard == "text 2" }
    }

    @MainActor func testRecoversWhenVisionHangs() async {
        let mac = FakeMac(limits: quick())
        mac.recognize = { _ in await hang(); return "too late" }
        mac.controller.request(.original)
        mac.controller.select(1)
        await mac.waitUntil("given up") { mac.events.contains(.failed("Reading the text took too long.")) }
        XCTAssertTrue(mac.events.contains(.stillReading), "a long wait must not look like nothing happened")

        // The abandoned call returns after all. Its text must not appear out of nowhere.
        hungCalls.forEach { $0.resume() }
        hungCalls = []
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(mac.clipboard, "what was there before")
    }

    @MainActor func testShortcutWorksAgainAfterMissingDisplayOrPermission() {
        let mac = FakeMac()
        mac.hasDisplay = false
        mac.controller.request(.original)
        XCTAssertFalse(mac.controller.isSelecting)
        mac.hasDisplay = true
        mac.isPermitted = false
        mac.controller.request(.original)
        XCTAssertFalse(mac.isSelectionVisible)
        mac.isPermitted = true
        mac.controller.request(.original)
        XCTAssertTrue(mac.isSelectionVisible)
        XCTAssertEqual(mac.events, [.noDisplay, .needsPermission, .selecting])
    }

    // MARK: - One capture at a time

    @MainActor func testNewSelectionReplacesOneStillBeingRead() async {
        let mac = FakeMac()
        var finishFirst: CheckedContinuation<Void, Never>?
        mac.recognize = { image in
            if image == 1 { await withCheckedContinuation { finishFirst = $0 } }
            return "text \(image)"
        }
        mac.controller.request(.original)
        mac.controller.select(1)
        await mac.waitUntil("reading") { finishFirst != nil }
        mac.controller.request(.original)
        mac.controller.select(2)
        await mac.waitUntil("second copied") { mac.clipboard == "text 2" }

        finishFirst?.resume()
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(mac.clipboard, "text 2", "an older capture must not overwrite a newer one")
    }

    @MainActor func testSelectionOnlyCountsWhileSelecting() async {
        let mac = FakeMac()
        mac.controller.select(1)
        mac.controller.request(.original)
        mac.controller.cancelSelection()
        mac.controller.select(2)
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(mac.clipboard, "what was there before")
        XCTAssertEqual(mac.events, [.selecting, .cancelled])
    }

    // MARK: - The clipboard survives everything but success

    @MainActor func testClipboardIsKeptUnlessThereIsText() async {
        let mac = FakeMac()
        let cases: [(@MainActor (Int) async throws -> String, CaptureEvent)] = [
            ({ _ in "" }, .nothingFound),
            ({ _ in " \n\t " }, .nothingFound),
            ({ _ in throw Broken() }, .failed("It broke.")),
        ]
        for (recognize, expected) in cases {
            mac.recognize = recognize
            mac.controller.request(.original)
            mac.controller.select(1)
            await mac.waitUntil("finished") { !mac.controller.isReading }
            XCTAssertEqual(mac.events.last, expected)
            XCTAssertEqual(mac.clipboard, "what was there before")
        }
    }

    @MainActor func testAccessDeniedDuringTheCaptureLeadsToThePermissionHelp() async {
        // macOS 15 asks for confirmation now and then, even with access on.
        let mac = FakeMac()
        mac.capture = { _ in throw ScreenAccessDenied() }
        mac.controller.request(.original)
        mac.controller.select(1)
        await mac.waitUntil("finished") { !mac.controller.isReading }
        XCTAssertEqual(mac.events.last, .needsPermission)
        XCTAssertEqual(mac.clipboard, "what was there before")
    }

    @MainActor func testCancelKeepsTheClipboard() {
        let mac = FakeMac()
        mac.controller.request(.original)
        mac.controller.cancelSelection()
        mac.controller.cancelSelection()
        XCTAssertFalse(mac.isSelectionVisible)
        XCTAssertEqual(mac.events, [.selecting, .cancelled])
        XCTAssertEqual(mac.clipboard, "what was there before")
    }

    @MainActor func testRefusedClipboardIsReportedInsteadOfConfirmed() async {
        let mac = FakeMac()
        mac.clipboardWorks = false
        mac.controller.request(.original)
        mac.controller.select(1)
        await mac.waitUntil("finished") { !mac.controller.isReading }
        XCTAssertEqual(mac.events.last, .failed("The clipboard did not accept the text."))
    }

    @MainActor func testChangedDisplaysOnlyMatterDuringASelection() {
        let mac = FakeMac()
        mac.controller.displaysChanged()
        XCTAssertEqual(mac.timesShown, 0)
        mac.controller.request(.code)
        mac.controller.displaysChanged()
        XCTAssertEqual(mac.timesShown, 2)
    }

    func testCountsAreWordedCorrectly() {
        let timing = CaptureTiming(capture: .milliseconds(45), recognition: .milliseconds(1210))
        XCTAssertEqual(CaptureEvent.copied(characters: 1, timing: timing).message, "Copied 1 character")
        XCTAssertEqual(CaptureEvent.copied(characters: 142, timing: timing).message, "Copied 142 characters")
        XCTAssertEqual(timing.total.milliseconds, 1255)
    }

    // MARK: - Everything at once

    @MainActor func testRandomUseNeverBreaksTheRules() async {
        for seed in 0..<60 {
            var random = SeededGenerator(seed: UInt64(seed))
            let mac = FakeMac(limits: quick(.milliseconds(60)))
            var lastSelected = 0
            var newestCopied = 0
            mac.capture = { region in
                if region % 7 == 0 { await hang() }
                if region % 5 == 0 { throw Broken() }
                try? await Task.sleep(for: .milliseconds(region % 4))
                return region
            }
            mac.recognize = { image in
                if image % 11 == 0 { await hang() }
                try? await Task.sleep(for: .milliseconds(image % 6))
                return image % 9 == 0 ? "" : "\(image)"
            }
            for _ in 0..<40 {
                switch Int.random(in: 0..<10, using: &random) {
                case 0..<4:
                    mac.isPermitted = Int.random(in: 0..<10, using: &random) > 0
                    mac.hasDisplay = Int.random(in: 0..<10, using: &random) > 0
                    mac.controller.request(OutputMode.allCases.randomElement(using: &random)!)
                    XCTAssertEqual(mac.isSelectionVisible, mac.isPermitted && mac.hasDisplay,
                                   "seed \(seed): a press must always bring up the selection")
                case 4..<7:
                    lastSelected += 1
                    let wasSelecting = mac.controller.isSelecting
                    mac.controller.select(lastSelected)
                    XCTAssertEqual(mac.controller.isReading || !wasSelecting, true)
                    XCTAssertFalse(mac.isSelectionVisible)
                case 7: mac.controller.cancelSelection()
                case 8: mac.controller.displaysChanged()
                default: try? await Task.sleep(for: .milliseconds(Int.random(in: 0..<8, using: &random)))
                }
                XCTAssertEqual(mac.controller.isSelecting, mac.isSelectionVisible, "seed \(seed)")
                if let copied = Int(mac.clipboard) {
                    XCTAssertGreaterThanOrEqual(copied, newestCopied, "seed \(seed): an older capture replaced a newer one")
                    newestCopied = copied
                }
            }
            await mac.waitUntil("everything settled, seed \(seed)") { !mac.controller.isReading }
            hungCalls.forEach { $0.resume() }
            hungCalls = []
        }
    }
}
