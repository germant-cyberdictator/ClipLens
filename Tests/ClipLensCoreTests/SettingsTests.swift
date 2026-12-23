import XCTest
@testable import ClipLensCore

final class SettingsTests: XCTestCase {

    func testDefaultShortcutIsControlOptionCommandT() {
        let shortcut = ClipLensSettings.defaultShortcut
        XCTAssertEqual(shortcut.keyCode, 0x11)
        XCTAssertEqual(shortcut.modifiers,
                       ClipLensSettings.modifierControl
                       | ClipLensSettings.modifierOption
                       | ClipLensSettings.modifierCommand)
        XCTAssertEqual(ClipLensSettings().shortcutDescription(
            keyCode: shortcut.keyCode, modifiers: shortcut.modifiers), "⌃ ⌥ ⌘ T")
    }

    func testSettingsRoundTripThroughStore() {
        let store = InMemorySettingsStore()
        let repo = SettingsRepository(store: store)
        let original = ClipLensSettings(
            outputMode: .code,
            recognitionLanguage: .hebrew,
            showDimensions: false,
            launchAtLogin: true,
            shortcutKeyCode: 0x00,
            shortcutModifiers: ClipLensSettings.modifierCommand
        )
        repo.save(original)
        XCTAssertEqual(repo.load(), original)
    }

    func testLoadDefaultsWhenStoreEmpty() {
        let repo = SettingsRepository(store: InMemorySettingsStore())
        XCTAssertEqual(repo.load(), ClipLensSettings())
    }

    func testLoadFallsBackOnCorruptValues() {
        let store = InMemorySettingsStore()
        store.set("not-a-mode", forKey: SettingsRepository.outputModeKey)
        store.set("klingon", forKey: SettingsRepository.recognitionLanguageKey)
        let loaded = SettingsRepository(store: store).load()
        XCTAssertEqual(loaded.outputMode, .original)
        XCTAssertEqual(loaded.recognitionLanguage, .auto)
    }

    func testAvailableLanguagesKeepsPriorityAndFiltersUnsupported() {
        let available = RecognitionLanguage.available(from: ["en", "he", "fr-FR", "de-DE"])
        XCTAssertEqual(Array(available.prefix(4)), [.auto, .english, .hebrew, .french])
        XCTAssertFalse(available.contains(.japanese))
        XCTAssertFalse(available.contains(.arabic))
    }

    func testAvailableLanguagesAcceptsBareSubtag() {
        let available = RecognitionLanguage.available(from: ["en", "he"])
        XCTAssertTrue(available.contains(.english))
        XCTAssertTrue(available.contains(.hebrew))
    }

    func testAvailableLanguagesFallsBackToFullListWhenVisionReportsNothing() {
        let available = RecognitionLanguage.available(from: [])
        XCTAssertEqual(available.first, .auto)
        XCTAssertTrue(available.contains(.english))
        XCTAssertTrue(available.contains(.hebrew))
    }

    func testPreferredDefaultPrefersEnglishThenHebrewThenAuto() {
        XCTAssertEqual(RecognitionLanguage.preferredDefault(from: [.auto, .hebrew]), .hebrew)
        XCTAssertEqual(RecognitionLanguage.preferredDefault(from: [.auto, .hebrew, .english]), .english)
        XCTAssertEqual(RecognitionLanguage.preferredDefault(from: [.auto, .french]), .auto)
    }

    func testRightToLeftLanguages() {
        XCTAssertTrue(RecognitionLanguage.hebrew.isRightToLeft)
        XCTAssertTrue(RecognitionLanguage.arabic.isRightToLeft)
        XCTAssertFalse(RecognitionLanguage.english.isRightToLeft)
    }

    func testCodeModeDisablesLanguageCorrection() {
        XCTAssertTrue(OutputMode.code.disablesLanguageCorrection)
        XCTAssertFalse(OutputMode.original.disablesLanguageCorrection)
        XCTAssertFalse(OutputMode.paragraph.disablesLanguageCorrection)
    }
}
