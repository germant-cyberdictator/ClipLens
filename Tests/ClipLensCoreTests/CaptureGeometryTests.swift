import XCTest
@testable import ClipLensCore

final class CaptureGeometryTests: XCTestCase {

    private let mainDisplay = CaptureGeometry.DisplayInfo(
        bounds: PointRect(x: 0, y: 0, width: 1512, height: 982),
        backingScaleFactor: 2.0
    )
    // Second display to the left of the primary: negative origin.
    private let leftDisplay = CaptureGeometry.DisplayInfo(
        bounds: PointRect(x: -1440, y: 0, width: 1440, height: 900),
        backingScaleFactor: 2.0
    )

    func testSelectionMapsToRetinaPixels() {
        // Window at (100, 200), selection from (50, 50) size 200x100 pt.
        let crop = CaptureGeometry.pixelCrop(
            windowFrame: PointRect(x: 100, y: 200, width: 800, height: 600),
            selection: PointRect(x: 50, y: 50, width: 200, height: 100),
            display: mainDisplay,
            imagePixelSize: (width: 3024, height: 1964)
        )
        XCTAssertEqual(crop?.originX, 300)   // (100+50) * 2
        XCTAssertEqual(crop?.originY, 1264)  // (982-200-50-100) * 2
        XCTAssertEqual(crop?.width, 400)
        XCTAssertEqual(crop?.height, 200)
    }

    func testFullDisplayOverlayOnNegativeOriginDisplay() {
        // Overlay covers the whole left display (x=-1440). A selection
        // at local x=10, 2x scale, must map to pixel x=20 — not to a
        // value offset by the display origin.
        let crop = CaptureGeometry.pixelCrop(
            windowFrame: leftDisplay.bounds,
            selection: PointRect(x: 10, y: 10, width: 100, height: 50),
            display: leftDisplay,
            imagePixelSize: (width: 2880, height: 1800)
        )
        XCTAssertEqual(crop?.originX, 20)
        XCTAssertEqual(crop?.originY, 1680) // (900-10-50) * 2
        XCTAssertEqual(crop?.width, 200)
        XCTAssertEqual(crop?.height, 100)
    }

    func testNegativeDisplayOrigin() {
        let crop = CaptureGeometry.pixelCrop(
            windowFrame: PointRect(x: -1400, y: 100, width: 400, height: 400),
            selection: PointRect(x: 10, y: 10, width: 100, height: 50),
            display: leftDisplay,
            imagePixelSize: (width: 2880, height: 1800)
        )
        XCTAssertEqual(crop?.originX, 100)   // (-1400+10 - (-1440)) * 2
        XCTAssertEqual(crop?.originY, 1480)  // (900-100-10-50) * 2
        XCTAssertEqual(crop?.width, 200)
        XCTAssertEqual(crop?.height, 100)
    }

    func testDragAnyDirectionNormalizes() {
        let rect = PointRect.fromDrag(from: (x: 300, y: 400), to: (x: 100, y: 200))
        XCTAssertEqual(rect, PointRect(x: 100, y: 200, width: 200, height: 200))
    }

    func testCropClampedToImageBounds() {
        let crop = CaptureGeometry.pixelCrop(
            windowFrame: PointRect(x: 0, y: 0, width: 1512, height: 982),
            selection: PointRect(x: 1500, y: 0, width: 100, height: 100),
            display: mainDisplay,
            imagePixelSize: (width: 3024, height: 1964)
        )
        XCTAssertEqual(crop?.originX, 3000)
        XCTAssertEqual(crop?.width, 24) // clamped to the remaining 24 px
    }

    func testEmptySelectionRejected() {
        XCTAssertNil(CaptureGeometry.pixelCrop(
            windowFrame: PointRect(x: 0, y: 0, width: 100, height: 100),
            selection: PointRect(x: 0, y: 0, width: 0, height: 0),
            display: mainDisplay,
            imagePixelSize: (width: 3024, height: 1964)
        ))
    }

    func testDisplayContainingMostPicksLargerOverlap() {
        let rect = PointRect(x: -100, y: 100, width: 200, height: 200)
        XCTAssertEqual(
            CaptureGeometry.displayContainingMost(rect, of: [mainDisplay, leftDisplay]),
            mainDisplay
        )
        let rect2 = PointRect(x: -1000, y: 100, width: 200, height: 200)
        XCTAssertEqual(
            CaptureGeometry.displayContainingMost(rect2, of: [mainDisplay, leftDisplay]),
            leftDisplay
        )
    }
}
