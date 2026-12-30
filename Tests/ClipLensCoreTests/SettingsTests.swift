import XCTest
@testable import ClipLensCore

private final class MemoryStore: SettingsStore {
    var values: [String: Any] = [:]
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
}

final class SettingsTests: XCTestCase {

    private let store = MemoryStore()
    private var repository: SettingsRepository { SettingsRepository(store: store) }

    func testEmptyStoreGivesDefaults() {
        XCTAssertEqual(repository.load(), ClipLensSettings())
        XCTAssertEqual(repository.load().textShortcut, .standard)
        XCTAssertNil(repository.load().codeShortcut)
    }

    func testEverythingSurvivesARoundTrip() {
        var settings = ClipLensSettings()
        settings.outputMode = .code
        settings.language = RecognitionLanguage(id: "he-IL")
        settings.showDimensions = false
        settings.textShortcut = Shortcut(keyCode: 19, modifiers: [.shift, .command])
        settings.codeShortcut = Shortcut(keyCode: 20, modifiers: [.shift, .command])
        repository.save(settings)
        XCTAssertEqual(repository.load(), settings)

        settings.codeShortcut = nil
        repository.save(settings)
        XCTAssertEqual(repository.load(), settings, "a removed shortcut stays removed")
    }

    func testReadsSettingsSavedByVersionOne() {
        store.values = [
            "ClipLens.outputMode": "paragraph", "ClipLens.recognitionLanguage": "english",
            "ClipLens.showDimensions": false, "ClipLens.launchAtLogin": true,
            "ClipLens.shortcutKeyCode": 19, "ClipLens.shortcutModifiers": 0x60,
        ]
        let settings = repository.load()
        XCTAssertEqual(settings.outputMode, .paragraph)
        XCTAssertEqual(settings.language.id, "en-US")
        XCTAssertFalse(settings.showDimensions)
        XCTAssertEqual(settings.textShortcut.description, "⇧⌘2")
    }

    func testDamagedValuesFallBackInsteadOfCrashing() {
        // Version 1.0 crashed at launch on a negative key code.
        let damaged: [Any] = [-1, Int.max, 4000, "seventeen", 3.7, [1, 2], Data()]
        for value in damaged {
            store.values = [
                "ClipLens.outputMode": value, "ClipLens.recognitionLanguage": value,
                "ClipLens.showDimensions": value, "ClipLens.shortcutKeyCode": value, "ClipLens.shortcutModifiers": value,
            ]
            XCTAssertEqual(repository.load().outputMode, .original, "\(value)")
            XCTAssertEqual(repository.load().textShortcut, .standard, "\(value)")
        }
    }

    func testShortcutWithoutModifiersIsNeverLoaded() {
        // A bare T as a global shortcut would make the letter untypable.
        store.values = ["ClipLens.shortcutKeyCode": 17, "ClipLens.shortcutModifiers": 0]
        XCTAssertEqual(repository.load().textShortcut, .standard)
        store.values = ["ClipLens.shortcutKeyCode": 17, "ClipLens.shortcutModifiers": 0x20]
        XCTAssertEqual(repository.load().textShortcut, .standard)
    }

    func testFirstLaunchIsReportedOnce() {
        XCTAssertTrue(repository.isFirstLaunch())
        XCTAssertFalse(repository.isFirstLaunch())
    }
}

final class ShortcutTests: XCTestCase {

    func testDescriptionUsesTheOrderMacOSUses() {
        XCTAssertEqual(Shortcut.standard.description, "⌃⌥⌘T")
        XCTAssertEqual(Shortcut(keyCode: 19, modifiers: [.command, .shift]).description, "⇧⌘2")
        XCTAssertEqual(Shortcut(keyCode: 96, modifiers: []).description, "F5")
        XCTAssertEqual(Shortcut(keyCode: 49, modifiers: [.option]).description, "⌥Space")
        XCTAssertEqual(Shortcut(keyCode: 200, modifiers: [.command]).description, "⌘Key 200")
    }

    func testDescriptionFollowsTheKeyboardLayout() {
        // The key that prints Q on a US keyboard prints A on a French one.
        let shortcut = Shortcut(keyCode: 12, modifiers: [.control, .option])
        XCTAssertEqual(shortcut.description(keyName: "a"), "⌃⌥A")
        XCTAssertEqual(shortcut.menuKeyEquivalent(keyName: "a"), "a")
        XCTAssertEqual(Shortcut(keyCode: 96, modifiers: []).description(keyName: "x"), "F5", "function keys never change")
    }

    func testCarbonModifiersConvertBothWays() {
        XCTAssertEqual(Shortcut.standard.carbonModifiers, 0x1000 | 0x0800 | 0x0100)
        for raw in 0..<UInt32(16) {
            var modifiers: Shortcut.Modifiers = []
            if raw & 1 != 0 { modifiers.insert(.control) }
            if raw & 2 != 0 { modifiers.insert(.option) }
            if raw & 4 != 0 { modifiers.insert(.shift) }
            if raw & 8 != 0 { modifiers.insert(.command) }
            let shortcut = Shortcut(keyCode: 5, modifiers: modifiers)
            XCTAssertEqual(Shortcut(keyCode: 5, carbonModifiers: shortcut.carbonModifiers), shortcut)
        }
    }

    func testShortcutsThatWouldGetInTheWayAreRefused() {
        XCTAssertNotNil(Shortcut(keyCode: 17, modifiers: []).problem, "T")
        XCTAssertNotNil(Shortcut(keyCode: 17, modifiers: [.shift]).problem, "⇧T")
        XCTAssertNotNil(Shortcut(keyCode: 8, modifiers: [.command]).problem, "⌘C")
        XCTAssertNotNil(Shortcut(keyCode: 8, modifiers: [.control]).problem, "⌃C")
        XCTAssertNil(Shortcut.standard.problem)
        XCTAssertNil(Shortcut(keyCode: 19, modifiers: [.shift, .command]).problem, "⇧⌘2")
        XCTAssertNil(Shortcut(keyCode: 49, modifiers: [.option]).problem, "⌥Space")
        XCTAssertNil(Shortcut(keyCode: 96, modifiers: []).problem, "F5")
    }

    func testMenuKeyEquivalents() {
        XCTAssertEqual(Shortcut.standard.menuKeyEquivalent(keyName: nil), "t")
        XCTAssertEqual(Shortcut(keyCode: 122, modifiers: []).menuKeyEquivalent(keyName: nil), "\u{F704}", "NSF1FunctionKey")
        XCTAssertEqual(Shortcut(keyCode: 90, modifiers: []).menuKeyEquivalent(keyName: nil), "\u{F717}", "NSF20FunctionKey")
        XCTAssertEqual(Shortcut(keyCode: 126, modifiers: []).menuKeyEquivalent(keyName: nil), "\u{F700}", "NSUpArrowFunctionKey")
        XCTAssertNil(Shortcut(keyCode: 200, modifiers: []).menuKeyEquivalent(keyName: nil))
    }
}
