#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import ClipLensCore

final class CaptureRegionTests: XCTestCase {

    private let main = CGRect(x: 0, y: 0, width: 1512, height: 982)
    /// Left of the main display, so its origin is negative.
    private let left = CGRect(x: -1440, y: 0, width: 1440, height: 900)

    func testRetinaSelectionIsMeasuredFromTheTopLeftInPixels() {
        let region = CaptureRegion(selection: CGRect(x: 150, y: 250, width: 200, height: 100), display: main, scale: 2)
        XCTAssertEqual(region?.pixels, CGRect(x: 300, y: (982 - 350) * 2, width: 400, height: 200))
        XCTAssertEqual(region?.points, CGRect(x: 150, y: 982 - 350, width: 200, height: 100))
    }

    func testDisplayWithNegativeOrigin() {
        let region = CaptureRegion(selection: CGRect(x: -1430, y: 10, width: 100, height: 50), display: left, scale: 2)
        XCTAssertEqual(region?.pixels, CGRect(x: 20, y: 1680, width: 200, height: 100))
    }

    func testDisplayBelowTheMainOne() {
        let below = CGRect(x: 200, y: -1080, width: 1920, height: 1080)
        let region = CaptureRegion(selection: CGRect(x: 300, y: -100, width: 50, height: 40), display: below, scale: 1)
        XCTAssertEqual(region?.pixels, CGRect(x: 100, y: 60, width: 50, height: 40))
    }

    func testPartOutsideTheDisplayIsCutOffOnEverySide() {
        // 1.0 moved the origin back onto the display but kept the full
        // width, so the capture reached past the selection.
        let overLeft = CaptureRegion(selection: CGRect(x: -100, y: 400, width: 300, height: 50), display: main, scale: 2)
        XCTAssertEqual(overLeft?.pixels, CGRect(x: 0, y: 1064, width: 400, height: 100))
        let overTop = CaptureRegion(selection: CGRect(x: 0, y: 950, width: 10, height: 100), display: main, scale: 2)
        XCTAssertEqual(overTop?.pixels, CGRect(x: 0, y: 0, width: 20, height: 64))
        let overRight = CaptureRegion(selection: CGRect(x: 1500, y: 0, width: 100, height: 100), display: main, scale: 2)
        XCTAssertEqual(overRight?.pixels, CGRect(x: 3000, y: 1764, width: 24, height: 200))
        let overBottom = CaptureRegion(selection: CGRect(x: 0, y: -50, width: 10, height: 100), display: main, scale: 2)
        XCTAssertEqual(overBottom?.pixels, CGRect(x: 0, y: 1864, width: 20, height: 100))
    }

    func testFractionalEdgesGrowToWholePixels() {
        let region = CaptureRegion(selection: CGRect(x: 10.3, y: 20.3, width: 5.5, height: 4.4), display: main, scale: 2)
        XCTAssertEqual(region?.pixels, CGRect(x: 20, y: 1914, width: 12, height: 10))
        XCTAssertEqual(region?.points, CGRect(x: 10, y: 957, width: 6, height: 5))
    }

    func testNothingToCapture() {
        XCTAssertNil(CaptureRegion(selection: CGRect(x: 10, y: 10, width: 0, height: 50), display: main, scale: 2))
        XCTAssertNil(CaptureRegion(selection: CGRect(x: 5000, y: 10, width: 50, height: 50), display: main, scale: 2))
        XCTAssertNil(CaptureRegion(selection: CGRect(x: 10, y: 10, width: 50, height: 50), display: main, scale: 0))
    }

    func testRandomSelectionsStayOnTheDisplayAndCoverWhatWasSelected() {
        var random = SeededGenerator(seed: 5)
        for _ in 0..<5000 {
            let scale = CGFloat([1, 1.5, 2, 3].randomElement(using: &random)!)
            let display = CGRect(x: .random(in: -4000...4000, using: &random).rounded(),
                                 y: .random(in: -3000...3000, using: &random).rounded(),
                                 width: CGFloat(Int.random(in: 400...3000, using: &random) * 2),
                                 height: CGFloat(Int.random(in: 300...2000, using: &random) * 2))
            let selection = CGRect(x: display.minX + .random(in: -500...3000, using: &random),
                                   y: display.minY + .random(in: -500...2000, using: &random),
                                   width: .random(in: 0.1...3000, using: &random),
                                   height: .random(in: 0.1...2000, using: &random))
            let visible = selection.intersection(display)
            guard let region = CaptureRegion(selection: selection, display: display, scale: scale) else {
                XCTAssertTrue(visible.isEmpty)
                continue
            }
            let image = CGRect(x: 0, y: 0, width: display.width * scale, height: display.height * scale)
            XCTAssertTrue(image.contains(region.pixels), "\(region) is not inside \(image)")
            XCTAssertEqual(region.pixels, region.pixels.integral)
            // Never smaller than the visible part, never more than a pixel larger per side.
            XCTAssertGreaterThanOrEqual(region.pixels.width, visible.width * scale - 0.001)
            XCTAssertLessThanOrEqual(region.pixels.width, visible.width * scale + 2)
            XCTAssertGreaterThanOrEqual(region.pixels.height, visible.height * scale - 0.001)
            XCTAssertLessThanOrEqual(region.pixels.height, visible.height * scale + 2)
            XCTAssertEqual(region.points.minX, visible.minX - display.minX, accuracy: 1 / scale + 0.001)
            XCTAssertEqual(region.points.minY, display.maxY - visible.maxY, accuracy: 1 / scale + 0.001)
        }
    }
}
