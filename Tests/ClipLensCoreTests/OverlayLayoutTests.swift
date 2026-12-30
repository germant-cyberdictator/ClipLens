#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import ClipLensCore

final class OverlayLayoutTests: XCTestCase {

    private let bounds = CGRect(x: 0, y: 0, width: 1512, height: 982)

    func testDragWorksInEveryDirection() {
        let expected = CGRect(x: 100, y: 200, width: 200, height: 150)
        for (start, end) in [((100, 200), (300, 350)), ((300, 350), (100, 200)), ((100, 350), (300, 200)), ((300, 200), (100, 350))] {
            var drag = DragSelection(start: CGPoint(x: start.0, y: start.1), bounds: bounds)
            drag.move(to: CGPoint(x: end.0, y: end.1))
            XCTAssertEqual(drag.rect, expected)
            XCTAssertTrue(drag.isDeliberate)
        }
    }

    func testDragStopsAtTheEdgeOfTheDisplay() {
        var drag = DragSelection(start: CGPoint(x: 100, y: 100), bounds: bounds)
        drag.move(to: CGPoint(x: -500, y: 5000))
        XCTAssertEqual(drag.rect, CGRect(x: 0, y: 100, width: 100, height: 882))
        drag.move(to: CGPoint(x: 200, y: 200))
        XCTAssertEqual(drag.rect, CGRect(x: 100, y: 100, width: 100, height: 100))
    }

    func testClickIsNotASelection() {
        var drag = DragSelection(start: CGPoint(x: 100, y: 100), bounds: bounds)
        XCTAssertFalse(drag.isDeliberate)
        drag.move(to: CGPoint(x: 102, y: 101))
        XCTAssertFalse(drag.isDeliberate)
        drag.move(to: CGPoint(x: 300, y: 102))
        XCTAssertFalse(drag.isDeliberate, "a line has no height to read")
        drag.move(to: CGPoint(x: 112, y: 112))
        XCTAssertTrue(drag.isDeliberate)
    }

    func testSurroundingsCoverEverythingButTheSelection() {
        var random = SeededGenerator(seed: 9)
        for _ in 0..<500 {
            var drag = DragSelection(start: CGPoint(x: .random(in: 0...1512, using: &random), y: .random(in: 0...982, using: &random)), bounds: bounds)
            drag.move(to: CGPoint(x: .random(in: -50...1600, using: &random), y: .random(in: -50...1000, using: &random)))
            let pieces = OverlayLayout.surroundings(of: drag.rect, in: bounds)
            let area = pieces.reduce(0) { $0 + $1.width * $1.height }
            XCTAssertEqual(area + drag.rect.width * drag.rect.height, bounds.width * bounds.height, accuracy: 0.01)
            for (index, piece) in pieces.enumerated() {
                XCTAssertGreaterThanOrEqual(piece.size.width, 0)
                XCTAssertGreaterThanOrEqual(piece.size.height, 0)
                for other in pieces[(index + 1)...] + [drag.rect] {
                    let shared = piece.intersection(other)
                    XCTAssertTrue(shared.isNull || shared.width * shared.height < 0.001, "\(piece) overlaps \(other)")
                }
            }
        }
    }

    func testLabelStaysOnScreen() {
        let size = CGSize(width: 90, height: 24)
        XCTAssertEqual(OverlayLayout.labelOrigin(size: size, selection: CGRect(x: 400, y: 400, width: 200, height: 100), bounds: bounds),
                       CGPoint(x: 455, y: 368), "below the selection")
        XCTAssertEqual(OverlayLayout.labelOrigin(size: size, selection: CGRect(x: 400, y: 10, width: 200, height: 100), bounds: bounds),
                       CGPoint(x: 455, y: 118), "above when there is no room below")
        let everything = OverlayLayout.labelOrigin(size: size, selection: bounds, bounds: bounds)
        XCTAssertTrue(bounds.contains(CGRect(origin: everything, size: size)))
        let corner = OverlayLayout.labelOrigin(size: size, selection: CGRect(x: 0, y: 900, width: 10, height: 82), bounds: bounds)
        XCTAssertTrue(bounds.contains(CGRect(origin: corner, size: size)))
    }

    func testDisplayUnderThePointer() {
        let frames = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: -1440, y: 0, width: 1440, height: 900)]
        XCTAssertEqual(OverlayLayout.displayIndex(at: CGPoint(x: 10, y: 10), frames: frames), 0)
        XCTAssertEqual(OverlayLayout.displayIndex(at: CGPoint(x: -1, y: 10), frames: frames), 1)
        XCTAssertEqual(OverlayLayout.displayIndex(at: CGPoint(x: 700, y: 982), frames: frames), 0, "in the menu bar, at the very top")
        XCTAssertNil(OverlayLayout.displayIndex(at: CGPoint(x: -10, y: 950), frames: frames))
    }
}
