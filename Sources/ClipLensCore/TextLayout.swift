#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// One piece of recognized text and where it was found.
///
/// `box` uses Vision's convention: normalized to the image, origin at the
/// bottom left. Keeping this free of Vision types lets the layout code be
/// tested on any platform.
public struct RecognizedLine: Sendable, Equatable {
    public let text: String
    public let box: CGRect

    public init(text: String, box: CGRect) {
        self.text = text
        self.box = box
    }
}

/// Recognized text with stray whitespace removed.
struct Fragment: Equatable {
    let text: String
    let box: CGRect

    init?(_ line: RecognizedLine) {
        let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        self.text = text
        self.box = line.box
    }
}

/// Fragments that sit on the same visual line.
struct Row {
    private(set) var fragments: [Fragment]
    private(set) var midY: CGFloat
    private(set) var height: CGFloat

    init(_ fragment: Fragment) {
        fragments = [fragment]
        midY = fragment.box.midY
        height = fragment.box.height
    }

    /// Fragments of one line rarely line up to the pixel. They belong
    /// together when their centers are closer than half the smaller height.
    func accepts(_ fragment: Fragment) -> Bool {
        abs(fragment.box.midY - midY) < min(fragment.box.height, height) / 2
    }

    mutating func add(_ fragment: Fragment) {
        let count = CGFloat(fragments.count)
        midY = (midY * count + fragment.box.midY) / (count + 1)
        height = (height * count + fragment.box.height) / (count + 1)
        fragments.append(fragment)
    }

    mutating func sort(rightToLeft: Bool) {
        fragments.sort {
            rightToLeft ? $0.box.maxX > $1.box.maxX : $0.box.minX < $1.box.minX
        }
    }
}

/// Works out the order in which recognized fragments should be read.
enum ReadingOrder {

    /// Top-to-bottom lines, each ordered in its own reading direction.
    static func rows(_ fragments: [Fragment], rightToLeft: Bool) -> [Row] {
        let topDown = fragments.sorted {
            $0.box.midY != $1.box.midY ? $0.box.midY > $1.box.midY : $0.box.minX < $1.box.minX
        }
        var rows: [Row] = []
        for fragment in topDown {
            if let last = rows.last, last.accepts(fragment) {
                rows[rows.count - 1].add(fragment)
            } else {
                rows.append(Row(fragment))
            }
        }
        for index in rows.indices {
            let text = rows[index].fragments.map(\.text).joined()
            rows[index].sort(rightToLeft: Script.isRightToLeft(text) ?? rightToLeft)
        }
        return rows
    }

    /// Splits side-by-side columns of running text into blocks, so that a
    /// two-column article is read column by column. Tables, forms and
    /// anything ambiguous stay in one block and are read row by row.
    static func blocks(_ fragments: [Fragment], rightToLeft: Bool) -> [[Fragment]] {
        guard let columns = proseColumns(fragments) else { return [fragments] }

        // A headline above the columns covers several of them. Read what is
        // above it, then the headline, then what is below.
        let headlines = fragments.filter { fragment in
            columns.filter { $0.lowerBound < fragment.box.maxX && $0.upperBound > fragment.box.minX }.count > 1
        }
        if let headline = headlines.max(by: { $0.box.midY < $1.box.midY }) {
            let above = fragments.filter { $0 != headline && $0.box.midY >= headline.box.midY }
            let below = fragments.filter { $0.box.midY < headline.box.midY }
            return [above, [headline], below].filter { !$0.isEmpty }.flatMap {
                $0.count == 1 ? [$0] : blocks($0, rightToLeft: rightToLeft)
            }
        }

        let ordered = rightToLeft ? columns.reversed() : columns
        return ordered.map { column in fragments.filter { column.contains($0.box.midX) } }
    }

    /// The horizontal extent of each text column, or nil when the capture
    /// does not clearly consist of several columns of prose.
    private static func proseColumns(_ fragments: [Fragment]) -> [ClosedRange<CGFloat>]? {
        guard let cell = characterWidth(fragments),
              let left = fragments.map(\.box.minX).min(),
              let right = fragments.map(\.box.maxX).max() else { return nil }

        let narrow = fragments
            .filter { $0.box.width < (right - left) * 0.6 }
            .sorted { $0.box.minX < $1.box.minX }
        var columns: [[Fragment]] = []
        var edge = left
        for fragment in narrow {
            if columns.isEmpty || fragment.box.minX - edge >= cell * 1.5 { columns.append([]) }
            columns[columns.count - 1].append(fragment)
            edge = max(edge, fragment.box.maxX)
        }
        guard columns.count > 1, columns.allSatisfy(isProse) else { return nil }

        // Columns stand next to each other. Blocks that merely start at
        // different indents do not count.
        let bottoms = columns.map { $0.map(\.box.minY).min() ?? 0 }
        let tops = columns.map { $0.map(\.box.maxY).max() ?? 0 }
        let shared = (tops.min() ?? 0) - (bottoms.max() ?? 0)
        let shortest = zip(tops, bottoms).map(-).min() ?? 0
        guard shared > shortest / 2 else { return nil }

        return columns.map { column in
            (column.map(\.box.minX).min() ?? 0)...(column.map(\.box.maxX).max() ?? 0)
        }
    }

    /// Running text has several words per line and mostly full lines.
    /// Table cells and labels fail one of the two.
    private static func isProse(_ column: [Fragment]) -> Bool {
        guard column.count >= 3,
              let left = column.map(\.box.minX).min(),
              let right = column.map(\.box.maxX).max() else { return false }
        let words = column.map { Script.wordCount($0.text) }.sorted()
        let full = column.filter { $0.box.width >= (right - left) * 0.8 }
        return words[words.count / 2] >= 4 && full.count * 5 >= column.count * 3
    }

    /// Typical width of one character cell, in the boxes' own units.
    ///
    /// Long lines count for more: a box hugs the ink, so the missing side
    /// bearing distorts a two-letter fragment far more than a long one.
    static func characterWidth(_ fragments: [Fragment]) -> CGFloat? {
        var samples: [(width: CGFloat, weight: Int)] = []
        for fragment in fragments {
            let columns = fragment.text.displayColumns
            guard columns > 0, fragment.box.width > 0 else { continue }
            samples.append((width: fragment.box.width / (CGFloat(columns) - 0.25), weight: columns))
        }
        samples.sort { $0.width < $1.width }

        let total = samples.reduce(0) { $0 + $1.weight }
        var seen = 0
        for sample in samples {
            seen += sample.weight
            if seen * 2 > total { return sample.width }
        }
        return nil
    }
}

/// Finds blank lines from the distance between rows.
struct LineSpacing {
    private let pitch: CGFloat?

    init(_ rows: [Row]) {
        let distances = zip(rows, rows.dropFirst()).map { $0.midY - $1.midY }.sorted()
        // The lower median ignores the paragraph gaps we are looking for.
        // A single distance says nothing about what is typical.
        pitch = distances.count > 1 ? distances[(distances.count - 1) / 2] : nil
    }

    /// How much further apart two rows are than neighbouring lines usually
    /// are. 1 is normal, 2 leaves room for one empty line.
    func ratio(_ upper: Row, _ lower: Row) -> CGFloat {
        let distance = upper.midY - lower.midY
        if let pitch, pitch > 0 { return distance / pitch }
        let height = max(upper.height, lower.height)
        return height > 0 && distance > height * 2.5 ? 2 : 1
    }
}
