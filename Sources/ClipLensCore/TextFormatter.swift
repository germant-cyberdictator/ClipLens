#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Turns recognized lines into the plain text that goes on the clipboard.
public struct TextFormatter: Sendable {
    public init() {}

    /// Returns an empty string when there is nothing worth copying.
    public func format(_ lines: [RecognizedLine], mode: OutputMode) -> String {
        let fragments = lines.compactMap(Fragment.init)
        guard !fragments.isEmpty else { return "" }
        switch mode {
        case .original: return original(fragments)
        case .paragraph: return paragraph(fragments)
        case .code: return code(fragments)
        }
    }

    // MARK: - Original formatting

    private func original(_ fragments: [Fragment]) -> String {
        let cell = ReadingOrder.characterWidth(fragments) ?? 0
        return blocks(fragments).map { rows in
            let spacing = LineSpacing(rows)
            var text = ""
            for (index, row) in rows.enumerated() {
                if index > 0 {
                    text += spacing.ratio(rows[index - 1], row) > 1.45 ? "\n\n" : "\n"
                }
                text += joinCells(row, characterWidth: cell)
            }
            return text
        }.joined(separator: "\n")
    }

    /// Joins one line. A wide gap separates table cells, and a tab is what
    /// browsers and spreadsheets use for those.
    private func joinCells(_ row: Row, characterWidth: CGFloat) -> String {
        var text = ""
        var previous: Fragment?
        for fragment in row.fragments {
            if let previous {
                let gap = max(fragment.box.minX - previous.box.maxX,
                              previous.box.minX - fragment.box.maxX)
                text += characterWidth > 0 && gap >= characterWidth * 3 ? "\t" : " "
            }
            text += fragment.text
            previous = fragment
        }
        return text
    }

    // MARK: - Single paragraph

    private func paragraph(_ fragments: [Fragment]) -> String {
        blocks(fragments).joined().flatMap(\.fragments).reduce(into: "") { text, fragment in
            if text.last == "\u{00AD}" {
                text.removeLast() // soft hyphen: only visible because the line broke here
            } else if needsSpace(between: text, and: fragment.text) {
                text += " "
            }
            text += fragment.text
        }
    }

    private func needsSpace(between text: String, and next: String) -> Bool {
        guard let last = text.last, let first = next.first else { return false }
        if last.isUnspaced && first.isUnspaced { return false }
        // "well-" + "known". The hyphen stays: whether it belongs to the word
        // cannot be told from the picture, and dropping it could lose text.
        if last == "-" || last == "\u{2010}" {
            return !(text.dropLast().last?.isLetter == true && first.isLetter)
        }
        return true
    }

    private func blocks(_ fragments: [Fragment]) -> [[Row]] {
        let rightToLeft = Script.isRightToLeft(fragments.map(\.text).joined()) ?? false
        return ReadingOrder.blocks(fragments, rightToLeft: rightToLeft)
            .map { ReadingOrder.rows($0, rightToLeft: rightToLeft) }
    }

    // MARK: - Code and terminal

    /// Places every fragment at the character cell it was seen in, which
    /// restores indentation as well as aligned columns in terminal output.
    private func code(_ fragments: [Fragment]) -> String {
        let rows = ReadingOrder.rows(fragments, rightToLeft: false)
        let left = fragments.map(\.box.minX).min() ?? 0
        let cell = ReadingOrder.characterWidth(fragments) ?? 0
        func column(_ fragment: Fragment) -> CGFloat {
            cell > 0 ? (fragment.box.minX - left) / cell : 0
        }

        let indents = Indentation(rows.compactMap { $0.fragments.first.map(column) })
        let spacing = LineSpacing(rows)
        var text = ""
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let emptyLines = Int(spacing.ratio(rows[index - 1], row).rounded()) - 1
                text += String(repeating: "\n", count: 1 + min(max(emptyLines, 0), 2))
            }
            var line = ""
            for fragment in row.fragments {
                let start = line.isEmpty ? indents.column(for: column(fragment)) : Int(column(fragment).rounded())
                let gap = max(start - line.displayColumns, line.isEmpty ? 0 : 1)
                line += String(repeating: " ", count: min(gap, 400)) + CodeText.clean(fragment.text)
            }
            text += line
        }
        return text
    }
}

/// Settles measured line starts on whole columns.
///
/// The ink of `.` starts almost half a cell further right than the ink of
/// `W`, so lines with the same indent measure slightly differently. Starts
/// that are close together are treated as one indent level.
struct Indentation {
    private var levels: [(mean: CGFloat, members: Int)] = []

    init(_ measured: [CGFloat]) {
        for start in measured.sorted() {
            if let last = levels.last, start - last.mean < 0.6 {
                let total = last.mean * CGFloat(last.members) + start
                levels[levels.count - 1] = (total / CGFloat(last.members + 1), last.members + 1)
            } else {
                levels.append((start, 1))
            }
        }
    }

    func column(for start: CGFloat) -> Int {
        let level = levels.min { abs($0.mean - start) < abs($1.mean - start) }?.mean ?? start
        // Indents are nearly always even. Prefer those unless the
        // measurement clearly says otherwise, as in " * comment".
        let even = (level / 2).rounded() * 2
        return max(0, Int(abs(level - even) <= 0.6 ? even : level.rounded()))
    }
}

/// Undoes typographic substitutions that would break pasted code.
enum CodeText {
    static func clean(_ text: String) -> String {
        let characters = Array(text)
        var result = ""
        for (index, character) in characters.enumerated() {
            switch character {
            case "\u{201C}", "\u{201D}", "\u{201E}", "\u{201F}", "\u{2033}":
                result += "\""
            case "\u{2018}", "\u{2019}", "\u{201A}", "\u{201B}", "\u{2032}":
                result += "'"
            case "\u{00A0}", "\u{2002}", "\u{2003}", "\u{2007}", "\u{2009}", "\u{200A}", "\u{202F}":
                result += " "
            case "\u{2026}":
                result += "..."
            case "\u{2212}":
                result += "-"
            case "\u{2013}", "\u{2014}":
                result += flagDashes(at: index, in: characters) ?? String(character)
            default:
                result.append(character)
            }
        }
        return result
    }

    /// `--help` is often read as `—help`. A dash that starts a word is a
    /// command-line flag; a dash between words is left alone.
    private static func flagDashes(at index: Int, in characters: [Character]) -> String? {
        let startsWord = index == 0 || characters[index - 1].isWhitespace || "([{'\"`|".contains(characters[index - 1])
        let word = characters[(index + 1)...].prefix { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard startsWord, word.first?.isLetter == true else { return nil }
        return word.count > 1 ? "--" : "-"
    }
}
