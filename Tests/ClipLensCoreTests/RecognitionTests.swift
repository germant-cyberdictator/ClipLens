import XCTest
@testable import ClipLensCore

final class RecognitionPlanTests: XCTestCase {

    func testLargeRetinaCaptureIsUsedAsItIs() {
        let plan = RecognitionPlan(width: 2000, height: 1800, displayScale: 2)
        XCTAssertFalse(plan.needsCanvas)
        XCTAssertEqual(plan.canvasWidth, 2000)
        XCTAssertEqual(plan.canvasHeight, 1800)
    }

    func testTightSelectionGetsAMargin() {
        let plan = RecognitionPlan(width: 300, height: 40, displayScale: 2)
        XCTAssertEqual(plan.magnification, 1)
        XCTAssertEqual(plan.canvasWidth, 348)
        XCTAssertEqual(plan.canvasHeight, 88)
    }

    func testStandardResolutionIsDoubledUnlessHuge() {
        XCTAssertEqual(RecognitionPlan(width: 800, height: 600, displayScale: 1).magnification, 2)
        XCTAssertEqual(RecognitionPlan(width: 3840, height: 2160, displayScale: 1).magnification, 1)
    }

    func testBodyTextIsFoundInATallSelection() {
        // Vision's default of 1/32 means 56 px here, more than twice the
        // height of ordinary text.
        let tall = RecognitionPlan(width: 1200, height: 1800, displayScale: 2)
        XCTAssertLessThanOrEqual(tall.minimumTextHeight * 1800, 12.01)
        let small = RecognitionPlan(width: 400, height: 60, displayScale: 2)
        XCTAssertEqual(small.minimumTextHeight, 1 / 32)
    }

    func testEdgeColorIgnoresTextThatTouchesTheEdge() {
        let width = 40, height = 20, bytesPerRow = 40 * 4 + 32
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        func set(_ x: Int, _ y: Int, _ color: (UInt8, UInt8, UInt8)) {
            let offset = y * bytesPerRow + x * 4
            pixels[offset] = color.0; pixels[offset + 1] = color.1; pixels[offset + 2] = color.2; pixels[offset + 3] = 255
        }
        for y in 0..<height { for x in 0..<width { set(x, y, (30, 30, 46)) } }
        for x in 5..<15 { set(x, 0, (250, 250, 250)) } // a letter cut off at the top
        let color = pixels.withUnsafeBytes {
            PixelColor.alongEdge(ofRGBA: $0, bytesPerRow: bytesPerRow, x: 0, y: 0, width: width, height: height)
        }
        XCTAssertEqual(color, PixelColor(red: 30, green: 30, blue: 46))
    }

    func testEdgeColorRejectsAreasOutsideTheBitmap() {
        let pixels = [UInt8](repeating: 0, count: 10 * 4 * 10)
        pixels.withUnsafeBytes { bytes in
            XCTAssertNotNil(PixelColor.alongEdge(ofRGBA: bytes, bytesPerRow: 40, x: 0, y: 0, width: 10, height: 10))
            XCTAssertNil(PixelColor.alongEdge(ofRGBA: bytes, bytesPerRow: 40, x: 1, y: 0, width: 10, height: 10))
            XCTAssertNil(PixelColor.alongEdge(ofRGBA: bytes, bytesPerRow: 40, x: 0, y: 5, width: 10, height: 10))
            XCTAssertNil(PixelColor.alongEdge(ofRGBA: bytes, bytesPerRow: 40, x: 0, y: 0, width: 0, height: 10))
        }
    }
}

final class RecognitionLanguageTests: XCTestCase {

    private let supported = ["fr-FR", "en-US", "zh-Hans", "zh-Hant", "de-DE", "ar-SA", "he-IL", "en-US"]

    func testMenuStartsWithAutomaticEnglishAndHebrew() {
        let menu = RecognitionLanguage.menu(supportedTags: supported)
        XCTAssertEqual(menu.map(\.displayName), [
            "Automatic Detection", "English", "Hebrew", "Arabic", "Chinese (Simplified)", "Chinese (Traditional)", "French", "German",
        ])
    }

    func testMenuWithoutAnyReportedLanguageStillWorks() {
        XCTAssertEqual(RecognitionLanguage.menu(supportedTags: []), [.automatic])
    }

    func testLanguagesUnknownToClipLensAppearByName() {
        XCTAssertEqual(RecognitionLanguage(id: "th-TH").displayName, "Thai")
        XCTAssertEqual(RecognitionLanguage(id: "vi-VT").displayName, "Vietnamese")
    }

    func testSavedNamesFromVersionOneStillWork() {
        let menu = RecognitionLanguage.menu(supportedTags: supported)
        XCTAssertEqual(RecognitionLanguage(saved: "hebrew").resolved(in: menu).id, "he-IL")
        XCTAssertEqual(RecognitionLanguage(saved: "chineseTraditional").resolved(in: menu).id, "zh-Hant")
        XCTAssertEqual(RecognitionLanguage(saved: "auto").resolved(in: menu), .automatic)
    }

    func testUnavailableChoiceFallsBackToAutomatic() {
        let menu = RecognitionLanguage.menu(supportedTags: ["en-US"])
        XCTAssertEqual(RecognitionLanguage(id: "he").resolved(in: menu), .automatic)
        XCTAssertEqual(RecognitionLanguage(saved: "klingon").resolved(in: menu), .automatic)
    }

    func testHintsFollowTheUsersLanguages() {
        XCTAssertEqual(RecognitionLanguage.hints(preferredTags: ["fr-CA", "en-IL"], supportedTags: supported), ["fr-FR", "en-US", "he-IL"])
        XCTAssertEqual(RecognitionLanguage.hints(preferredTags: ["zh-Hans-CN"], supportedTags: supported), ["zh-Hans", "en-US", "he-IL"])
        XCTAssertEqual(RecognitionLanguage.hints(preferredTags: ["he-IL"], supportedTags: ["en-US"]), ["en-US"])
        XCTAssertEqual(RecognitionLanguage.hints(preferredTags: ["he-IL"], supportedTags: []), [])
    }
}
