import Foundation

/// Turns raw recognized lines into clipboard-ready plain text.
///
/// All three output modes share the same reading-order pass; they
/// differ only in how lines are joined and whether indentation is
/// reconstructed. The formatter is pure and platform-independent so
/// it can be unit-tested without Vision.
public struct TextFormatter: Sendable {
    public init() {}

    /// Format `lines` according to `mode`. Returns an empty string when
    /// there is nothing usable to copy; callers must treat that as a
    /// failure and leave the clipboard untouched.
    public func format(_ lines: [RecognizedLine], mode: OutputMode) -> String {
        let cleaned = Self.clean(lines)
        guard !cleaned.isEmpty else { return "" }
        switch mode {
        case .original:
            return cleaned.map(\.text).joined(separator: "\n")
        case .paragraph:
            return cleaned.map(\.text).joined(separator: " ")
        case .code:
            return formatCode(cleaned)
        }
    }

    // MARK: - Cleaning and reading order

    /// Trim stray whitespace, drop empty lines, and sort into
    /// top-to-bottom reading order using the bounding boxes.
    ///
    /// Vision reports lines in an order that is usually correct, but
    /// not guaranteed — especially for RTL and two-column layouts.
    /// Sorting by center-Y (descending, because Vision's origin is
    /// bottom-left) restores document order deterministically.
    static func clean(_ lines: [RecognizedLine]) -> [RecognizedLine] {
        lines
            .map { RecognizedLine(text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines),
                                  boundingBox: $0.boundingBox) }
            .filter { !$0.text.isEmpty }
            .sorted { lhs, rhs in
                if abs(lhs.centerY - rhs.centerY) > 0.004 {
                    return lhs.centerY > rhs.centerY // higher on screen first
                }
                // Same visual row: left-to-right. For RTL content the
                // caller should pass lines already in script order;
                // bounding boxes alone cannot tell direction reliably.
                return lhs.boundingBox.minX < rhs.boundingBox.minX
            }
    }

    // MARK: - Code and terminal mode

    /// Reconstruct indentation from bounding-box X positions.
    ///
    /// The leftmost line's X is treated as column zero; each line's
    /// indent is rounded to the nearest "tab" unit derived from the
    /// smallest positive X offset seen in the capture. This preserves
    /// code structure without inventing spaces the user never saw.
    private func formatCode(_ lines: [RecognizedLine]) -> String {
        guard let baseX = lines.map({ $0.boundingBox.minX }).min() else { return "" }
        let offsets = lines.map { $0.boundingBox.minX - baseX }.filter { $0 > 0.003 }
        let tabUnit = offsets.min() ?? 0.02
        let indentWidth = 4

        return lines.map { line in
            let steps = Int(((line.boundingBox.minX - baseX) / tabUnit).rounded())
            let indent = String(repeating: " ", count: max(0, steps) * indentWidth)
            return indent + line.text
        }.joined(separator: "\n")
    }
}
