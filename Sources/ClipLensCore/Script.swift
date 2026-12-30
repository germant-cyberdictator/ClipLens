/// The few facts about writing systems that text layout needs.
enum Script {

    /// The dominant direction of `text`, or nil when it has no letters.
    static func isRightToLeft(_ text: String) -> Bool? {
        var rightToLeft = 0
        var leftToRight = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            switch scalar.value {
            case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF: rightToLeft += 1
            default: leftToRight += 1
            }
        }
        return rightToLeft + leftToRight == 0 ? nil : rightToLeft > leftToRight
    }

    /// Words separated by spaces. Chinese and Japanese do not use spaces, so
    /// two of their characters count as one word.
    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).reduce(0) { count, word in
            count + max(1, word.filter(\.isUnspaced).count / 2)
        }
    }
}

extension Character {
    private var scalarValue: UInt32 { unicodeScalars.first?.value ?? 0 }

    /// Belongs to a script written without spaces between words.
    var isUnspaced: Bool {
        switch scalarValue {
        case 0x2E80...0x30FF, 0x31F0...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF,
             0xFF00...0xFFEF, 0x20000...0x3FFFD:
            return true
        default:
            return false
        }
    }

    /// Takes two cells in a terminal or monospaced editor.
    var isWide: Bool {
        switch scalarValue {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0x33FF, 0x3400...0x4DBF,
             0x4E00...0x9FFF, 0xA000...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6,
             0x1F300...0x1F64F, 0x1F900...0x1F9FF, 0x20000...0x3FFFD:
            return true
        default:
            return false
        }
    }
}

extension String {
    /// Width in monospaced character cells.
    var displayColumns: Int { reduce(0) { $0 + ($1.isWide ? 2 : 1) } }
}
