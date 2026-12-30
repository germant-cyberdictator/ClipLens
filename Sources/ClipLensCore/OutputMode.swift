/// How recognized text is laid out on the clipboard.
public enum OutputMode: String, CaseIterable, Identifiable, Sendable {
    /// Keeps line breaks, paragraph gaps and table rows.
    case original
    /// Joins everything into one line.
    case paragraph
    /// Rebuilds indentation and column alignment, character for character.
    case code

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .original: return "Original Formatting"
        case .paragraph: return "Plain Text / Single Paragraph"
        case .code: return "Code and Terminal"
        }
    }

    /// Code has to come out exactly as shown, so Vision may not "correct" it.
    public var usesLanguageCorrection: Bool { self != .code }
}
