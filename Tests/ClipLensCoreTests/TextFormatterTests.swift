#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import ClipLensCore

final class TextFormatterTests: XCTestCase {

    private let page = Typesetter()

    private func format(_ lines: [RecognizedLine], _ mode: OutputMode) -> String {
        TextFormatter().format(lines, mode: mode)
    }

    /// One prose line: 13 px per character, 40 px apart.
    private func prose(_ text: String, x: CGFloat = 40, row: CGFloat) -> RecognizedLine {
        page.piece(text, x: x, y: 40 + row * 40, width: CGFloat(text.count) * 13)
    }

    // MARK: - Reading order

    func testReadsTopToBottomWhateverTheInputOrder() {
        let lines = [prose("Third", row: 2), prose("First", row: 0), prose("Second", row: 1)]
        XCTAssertEqual(format(lines, .original), "First\nSecond\nThird")
    }

    func testPiecesOfOneLineStayTogetherWhenTheirHeightsDiffer() {
        // 1.0 sorted these by height, one pixel was enough to swap them.
        let small = Typesetter(size: CGSize(width: 1200, height: 60))
        let lines = [
            small.piece("Total due:", x: 60, y: 14, width: 150),
            small.piece("$45.00", x: 240, y: 13, width: 100),
        ]
        XCTAssertEqual(format(lines, .paragraph), "Total due: $45.00")
        XCTAssertEqual(format(lines.reversed(), .paragraph), "Total due: $45.00")
    }

    func testTableCellsAreSeparatedByTabsAndRowsByLines() {
        let lines = [
            prose("Item", x: 40, row: 0), prose("Price", x: 600, row: 0),
            prose("Notebook", x: 40, row: 1), prose("$4.50", x: 600, row: 1),
            prose("Fountain pen", x: 40, row: 2), prose("$32.00", x: 600, row: 2),
        ]
        XCTAssertEqual(format(lines.shuffled(), .original),
                       "Item\tPrice\nNotebook\t$4.50\nFountain pen\t$32.00")
    }

    func testColumnsOfProseAreReadOneAfterTheOther() {
        let left = ["The quick brown fox jumps", "over the lazy dog and then", "runs off into the forest."]
        let right = ["Meanwhile the second column", "talks about something else", "that has nothing to do with"]
        let lines = left.enumerated().map { prose($1, x: 40, row: CGFloat($0)) }
            + right.enumerated().map { prose($1, x: 800, row: CGFloat($0)) }
        XCTAssertEqual(format(lines.shuffled(), .original), (left + right).joined(separator: "\n"))
        XCTAssertEqual(format(lines.shuffled(), .paragraph), (left + right).joined(separator: " "))
    }

    func testHeadlineAcrossColumnsIsReadFirst() {
        let left = ["The quick brown fox jumps", "over the lazy dog and then", "runs off into the forest."]
        let right = ["Meanwhile the second column", "talks about something else", "that has nothing to do with"]
        let headline = page.piece("A headline that spans the entire width of the page", x: 40, y: 40, width: 1100)
        let lines = [headline]
            + left.enumerated().map { prose($1, x: 40, row: CGFloat($0 + 2)) }
            + right.enumerated().map { prose($1, x: 800, row: CGFloat($0 + 2)) }
        XCTAssertEqual(format(lines.shuffled(), .original),
                       ([headline.text] + left + right).joined(separator: "\n"))
    }

    func testTableWithDescriptionsIsNotMistakenForColumns() {
        let files = ["CaptureRegion.swift", "TextFormatter.swift", "RecognitionPlan.swift"]
        let notes = ["Snaps a selection to pixels", "Lays out recognized text", "Prepares the picture for OCR"]
        let lines = files.enumerated().map { prose($1, x: 40, row: CGFloat($0)) }
            + notes.enumerated().map { prose($1, x: 500, row: CGFloat($0)) }
        XCTAssertEqual(format(lines, .original), zip(files, notes).map { "\($0)\t\($1)" }.joined(separator: "\n"))
    }

    func testRightToLeftLinesAreOrderedFromTheRight() {
        let lines = [prose("עולם", x: 40, row: 0), prose("שלום", x: 600, row: 0), prose("סוף", x: 600, row: 1)]
        XCTAssertEqual(format(lines, .paragraph), "שלום עולם סוף")
    }

    func testEachLineKeepsItsOwnDirectionInMixedText() {
        let lines = [
            prose("מחיר:", x: 600, row: 0), prose("45 ש\"ח", x: 40, row: 0),
            prose("Price:", x: 40, row: 1), prose("12 USD", x: 600, row: 1),
        ]
        XCTAssertEqual(format(lines, .original), "מחיר:\t45 ש\"ח\nPrice:\t12 USD")
    }

    // MARK: - Original formatting

    func testParagraphGapBecomesAnEmptyLine() {
        let lines = [
            prose("First paragraph, line one", row: 0), prose("and line two.", row: 1),
            prose("Second paragraph.", row: 2.7), prose("Its last line.", row: 3.7),
        ]
        XCTAssertEqual(format(lines, .original),
                       "First paragraph, line one\nand line two.\n\nSecond paragraph.\nIts last line.")
    }

    func testEvenlySpacedListHasNoEmptyLines() {
        let lines = (0..<5).map { prose("Item \($0)", row: CGFloat($0) * 2) }
        XCTAssertEqual(format(lines, .original), "Item 0\nItem 1\nItem 2\nItem 3\nItem 4")
    }

    // MARK: - Single paragraph

    func testParagraphTrimsAndDropsEmptyLines() {
        let lines = [prose("  Hello  ", row: 0), prose("   ", row: 1), prose("World", row: 2)]
        XCTAssertEqual(format(lines, .paragraph), "Hello World")
    }

    func testWordBrokenAtAHyphenIsJoinedWithoutASpace() {
        XCTAssertEqual(format([prose("a well-", row: 0), prose("known fact", row: 1)], .paragraph), "a well-known fact")
        XCTAssertEqual(format([prose("wait -", row: 0), prose("really?", row: 1)], .paragraph), "wait - really?")
        XCTAssertEqual(format([prose("1914-", row: 0), prose("1918", row: 1)], .paragraph), "1914- 1918")
        XCTAssertEqual(format([prose("exam\u{00AD}", row: 0), prose("ple", row: 1)], .paragraph), "example")
    }

    func testChineseAndJapaneseLinesJoinWithoutSpaces() {
        XCTAssertEqual(format([prose("今日は良い", row: 0), prose("天気です。", row: 1)], .paragraph), "今日は良い天気です。")
        XCTAssertEqual(format([prose("你好", row: 0), prose("world", row: 1)], .paragraph), "你好 world")
        XCTAssertEqual(format([prose("안녕하세요", row: 0), prose("세계", row: 1)], .paragraph), "안녕하세요 세계")
    }

    // MARK: - Code and terminal

    func testCodeComesBackExactly() {
        let samples = [
            """
            func greet(_ names: [String]) {
                for name in names {
                    // Say hello to "everyone".
                    print("Hello, \\(name)!")
                }

                return
            }
            """,
            """
            services:
              web:
                image: "nginx:1.27"
                ports:
                  - "8080:80"
              db:
                image: postgres
            """,
            """
            /**
             * Returns the answer.
             * @param {number} x
             */
            export const answer = (x) => x ?? 42;
            """,
            """
            def main():
                if len(sys.argv) != 2:
                    print("usage: tool FILE", file=sys.stderr)
                    return 1

                with open(sys.argv[1]) as f:
                    for line in f:
                        yield line.strip()
            """,
            """
            $ curl -fsSL "https://example.com/v1?key=abc&n=2" | tar -xz -C ~/bin
            $ grep -rn 'TODO' ./src --include='*.swift'
            """,
        ]
        var random = SeededGenerator(seed: 7)
        for cell in stride(from: CGFloat(9), through: 24, by: 1.5) {
            let page = Typesetter(cell: cell, inkHeight: cell * 1.5, pitch: cell * 2)
            for sample in samples {
                XCTAssertEqual(format(page.monospaced(sample, using: &random), .code), sample, "cell width \(cell)")
            }
        }
    }

    func testTerminalColumnsStayAligned() {
        let listing = """
            total 48
            -rw-r--r--   1 anna    staff    1067 Dec 24 09:40 LICENSE
            drwxr-xr-x   4 anna    staff     128 Dec 23 10:21 Sources
            -rwxr-xr-x   1 root    wheel   20480 Dec  1 17:00 build.sh
            """
        var random = SeededGenerator(seed: 11)
        for _ in 0..<50 {
            XCTAssertEqual(format(page.monospaced(listing, using: &random), .code), listing)
        }
    }

    func testSlightlyShiftedLineDoesNotInflateTheIndentation() {
        // One glyph three pixels further right used to become the indent
        // unit, and a four-space indent came out as 68 spaces.
        let lines = [
            page.piece("func main() {", x: 100, y: 40), page.piece("let x = 1", x: 168, y: 74),
            page.piece("}", x: 104, y: 108),
        ]
        XCTAssertEqual(format(lines, .code), "func main() {\n    let x = 1\n}")
    }

    func testTypographicCharactersBecomePlainInCode() {
        func clean(_ text: String) -> String { format([page.piece(text, x: 40, y: 40)], .code) }
        XCTAssertEqual(clean("print(“it’s”)"), "print(\"it's\")")
        XCTAssertEqual(clean("func f(_ x: Int…)"), "func f(_ x: Int...)")
        XCTAssertEqual(clean("git commit —amend –m 'x'"), "git commit --amend -m 'x'")
        XCTAssertEqual(clean("x = a \u{2212} 1"), "x = a - 1")
        XCTAssertEqual(clean("// one — two, 3–4"), "// one — two, 3–4", "dashes in prose are not flags")
    }

    func testOtherModesKeepTypographicCharacters() {
        XCTAssertEqual(format([prose("“It’s fine…” — she said", row: 0)], .original), "“It’s fine…” — she said")
    }

    // MARK: - Robustness

    func testNothingUsableGivesAnEmptyString() {
        for mode in OutputMode.allCases {
            XCTAssertEqual(format([], mode), "")
            XCTAssertEqual(format([prose("  \n ", row: 0)], mode), "")
        }
    }

    func testDegenerateBoxesNeverLoseText() {
        let boxes = [CGRect.zero, CGRect(x: 0.5, y: 0.5, width: 0, height: 0), CGRect(x: -1, y: 2, width: 3, height: 1)]
        for mode in OutputMode.allCases {
            let lines = boxes.enumerated().map { RecognizedLine(text: "word\($0)", box: $1) }
            let result = format(lines, mode)
            for index in boxes.indices { XCTAssertTrue(result.contains("word\(index)"), "\(mode): \(result)") }
        }
    }

    func testRandomLayoutsKeepEveryPieceExactlyOnce() {
        var random = SeededGenerator(seed: 3)
        for round in 0..<400 {
            let words = (0..<Int.random(in: 1...40, using: &random)).map { "w\($0)x" }
            let lines = words.map { word in
                RecognizedLine(text: Bool.random(using: &random) ? word : "\(word) and more text here", box: CGRect(
                    x: .random(in: 0...0.9, using: &random), y: .random(in: 0...0.95, using: &random),
                    width: .random(in: 0.01...0.5, using: &random), height: .random(in: 0.01...0.08, using: &random)))
            }
            for mode in OutputMode.allCases {
                let found = format(lines, mode).split(whereSeparator: \.isWhitespace).filter { $0.hasPrefix("w") }
                XCTAssertEqual(found.map(String.init).sorted(), words.sorted(), "round \(round), \(mode)")
            }
        }
    }
}
