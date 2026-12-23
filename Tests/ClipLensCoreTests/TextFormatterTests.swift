import XCTest
@testable import ClipLensCore

final class TextFormatterTests: XCTestCase {

    private func line(_ text: String, x: Double = 0.1, y: Double = 0.8) -> RecognizedLine {
        RecognizedLine(text: text, boundingBox: NormalizedRect(x: x, y: y, width: 0.5, height: 0.05))
    }

    func testOriginalJoinsLinesWithNewlines() {
        let result = TextFormatter().format([
            line("Hello", y: 0.8), line("World", y: 0.7),
        ], mode: .original)
        XCTAssertEqual(result, "Hello\nWorld")
    }

    func testOriginalSortsTopToBottomRegardlessOfInputOrder() {
        let result = TextFormatter().format([
            line("Bottom", y: 0.2), line("Top", y: 0.9), line("Middle", y: 0.5),
        ], mode: .original)
        XCTAssertEqual(result, "Top\nMiddle\nBottom")
    }

    func testParagraphJoinsWithSingleSpaces() {
        let result = TextFormatter().format([
            line("Hello", y: 0.8), line("World", y: 0.7),
        ], mode: .paragraph)
        XCTAssertEqual(result, "Hello World")
    }

    func testParagraphTrimsAndDropsEmptyLines() {
        let result = TextFormatter().format([
            line("  Hello  ", y: 0.8), line("   ", y: 0.7), line("World", y: 0.6),
        ], mode: .paragraph)
        XCTAssertEqual(result, "Hello World")
    }

    func testEmptyInputReturnsEmptyString() {
        XCTAssertEqual(TextFormatter().format([], mode: .original), "")
        XCTAssertEqual(TextFormatter().format([line("   ")], mode: .code), "")
    }

    func testCodePreservesIndentationFromBoundingBoxes() {
        let result = TextFormatter().format([
            line("func main() {", x: 0.10, y: 0.8),
            line("let x = 1", x: 0.14, y: 0.7),
            line("print(x)", x: 0.14, y: 0.6),
            line("}", x: 0.10, y: 0.5),
        ], mode: .code)
        XCTAssertEqual(result, "func main() {\n    let x = 1\n    print(x)\n}")
    }

    func testCodePreservesPunctuationAndNumbersVerbatim() {
        let result = TextFormatter().format([
            line("curl https://example.com/api/v1?key=abc123", x: 0.1, y: 0.8),
            line("grep -rn \"TODO\" ./src --include='*.swift'", x: 0.1, y: 0.7),
        ], mode: .code)
        XCTAssertEqual(result, "curl https://example.com/api/v1?key=abc123\ngrep -rn \"TODO\" ./src --include='*.swift'")
    }

    func testSameRowLinesOrderLeftToRight() {
        let result = TextFormatter().format([
            line("right", x: 0.6, y: 0.8), line("left", x: 0.1, y: 0.8),
        ], mode: .original)
        XCTAssertEqual(result, "left\nright")
    }
}
