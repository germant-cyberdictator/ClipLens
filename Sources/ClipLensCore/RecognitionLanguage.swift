import Foundation

/// A recognition language as offered in the menu.
///
/// The list comes from the installed version of Vision, so languages added
/// by a macOS update appear without a new version of ClipLens.
public struct RecognitionLanguage: Hashable, Identifiable, Sendable {
    /// A language tag exactly as Vision reports it, or `auto`.
    public let id: String

    public init(id: String) {
        self.id = id
    }

    /// Vision works out the language by itself.
    public static let automatic = RecognitionLanguage(id: "auto")

    /// The tag to pass to Vision, or nil for automatic detection.
    public var visionTag: String? { self == .automatic ? nil : id }

    public var displayName: String {
        guard let tag = visionTag else { return "Automatic Detection" }
        let parts = LanguageParts(tag)
        let name = Locale(identifier: "en").localizedString(forLanguageCode: parts.language) ?? tag
        switch parts.script {
        case "hans": return name + " (Simplified)"
        case "hant": return name + " (Traditional)"
        default: return name
        }
    }

    // MARK: - Choosing

    /// Automatic first, then English and Hebrew, then the rest by name.
    public static func menu(supportedTags: [String]) -> [RecognitionLanguage] {
        let first = ["en", "he"]
        func rank(_ language: RecognitionLanguage) -> Int {
            first.firstIndex(of: LanguageParts(language.id).language) ?? first.count
        }
        var seen: Set<String> = []
        let languages = supportedTags
            .filter { seen.insert($0.lowercased()).inserted }
            .map(RecognitionLanguage.init(id:))
            .sorted {
                rank($0) != rank($1) ? rank($0) < rank($1) : $0.displayName < $1.displayName
            }
        return [.automatic] + languages
    }

    /// This choice as it exists in `available`. A language the installed
    /// Vision does not offer falls back to automatic detection.
    public func resolved(in available: [RecognitionLanguage]) -> RecognitionLanguage {
        if available.contains(self) { return self }
        guard let tag = visionTag else { return .automatic }
        return available.first { $0 != .automatic && LanguageParts($0.id) == LanguageParts(tag) } ?? .automatic
    }

    /// Languages to suggest to Vision while it detects the language itself:
    /// the user's own in their order, then English and Hebrew.
    public static func hints(preferredTags: [String], supportedTags: [String]) -> [String] {
        var hints: [String] = []
        for tag in preferredTags + ["en", "he"] {
            let wanted = LanguageParts(tag)
            if let match = supportedTags.first(where: { LanguageParts($0) == wanted }), !hints.contains(match) {
                hints.append(match)
            }
        }
        return hints
    }

    // MARK: - Saved values

    /// Reads a saved choice. ClipLens 1.0 stored names instead of tags.
    public init(saved: String) {
        self.init(id: Self.legacyNames[saved] ?? saved)
    }

    private static let legacyNames = [
        "english": "en-US", "hebrew": "he", "french": "fr-FR", "german": "de-DE",
        "italian": "it-IT", "portuguese": "pt-BR", "russian": "ru-RU", "spanish": "es-ES",
        "chineseSimplified": "zh-Hans", "chineseTraditional": "zh-Hant", "japanese": "ja-JP",
        "korean": "ko-KR", "arabic": "ar-SA", "hindi": "hi", "ukrainian": "uk-UA",
        "dutch": "nl-NL", "polish": "pl-PL",
    ]
}

/// The parts of a language tag that decide whether two tags mean the same
/// written language. Regions do not matter: `en-IL` reads like `en-US`.
private struct LanguageParts: Equatable {
    let language: String
    let script: String?

    init(_ tag: String) {
        let parts = tag.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)
        language = parts.first ?? tag
        script = parts.dropFirst().first { $0.count == 4 && $0.allSatisfy(\.isLetter) }
    }
}
