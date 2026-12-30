#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
@testable import ClipLensCore

/// A repeatable source of random numbers.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

/// Lays out text like a screen does and reports it like Vision does.
///
/// Vision's boxes hug the ink of a line. They start a little to the right of
/// the character cell, by an amount that depends on the first letter, and
/// neighbouring boxes differ by a pixel or so. Text separated by a wide gap
/// arrives as separate pieces, in no particular order.
struct Typesetter {
    var size = CGSize(width: 1600, height: 900)
    var origin = CGPoint(x: 40, y: 30)
    var cell: CGFloat = 17
    var inkHeight: CGFloat = 26
    var pitch: CGFloat = 34

    /// A box given in pixels from the top left, as seen on screen.
    func piece(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat? = nil, height: CGFloat? = nil) -> RecognizedLine {
        let height = height ?? inkHeight
        let width = width ?? CGFloat(text.displayColumns) * cell
        return RecognizedLine(text: text, box: CGRect(
            x: x / size.width, y: 1 - (y + height) / size.height,
            width: width / size.width, height: height / size.height))
    }

    /// Monospaced source text. Leading spaces, blank lines and gaps of three
    /// or more spaces only show up in the positions of the boxes.
    func monospaced(_ source: String, using random: inout SeededGenerator) -> [RecognizedLine] {
        var pieces: [RecognizedLine] = []
        for (row, line) in source.components(separatedBy: "\n").enumerated() {
            for (column, text) in Self.split(line) {
                let start = CGFloat(String(line.prefix(column)).displayColumns)
                let left = origin.x + (start + Self.bearing(text.first!)) * cell
                let right = origin.x + (start + CGFloat(text.displayColumns) - Self.bearing(text.last!)) * cell
                let x = left + CGFloat.random(in: -1...1, using: &random)
                let y = origin.y + CGFloat(row) * pitch + CGFloat.random(in: -2...2, using: &random)
                pieces.append(piece(text, x: x, y: y, width: right - left,
                                    height: inkHeight + CGFloat.random(in: -3...3, using: &random)))
            }
        }
        return pieces.shuffled(using: &random)
    }

    private static func split(_ line: String) -> [(column: Int, text: String)] {
        var pieces: [(Int, String)] = []
        let characters = Array(line)
        var start: Int?
        var spaces = 0
        for index in 0...characters.count {
            let isSpace = index == characters.count || characters[index] == " "
            if !isSpace {
                if start == nil { start = index }
                spaces = 0
            } else {
                spaces += 1
                if let from = start, spaces == 3 || index == characters.count {
                    pieces.append((from, String(characters[from...(index - spaces)])))
                    start = nil
                }
            }
        }
        return pieces
    }

    /// Empty space between the edge of a cell and the ink, as in Menlo.
    private static func bearing(_ character: Character) -> CGFloat {
        switch character {
        case ".", ",", ":", ";", "'": return 0.38
        case "(", ")", "[", "]", "{", "}", "|", "!", "\"": return 0.25
        case "i", "l", "1", "*", "-", "+", "/": return 0.14
        case "W", "M", "_", "@", "%", "#", "m", "w": return 0.02
        default: return 0.08
        }
    }
}
