import Foundation

/// Recognition languages ClipLens offers in the menu.
///
/// Vision's supported set grows between releases, so the menu only
/// ever shows languages the installed Vision revision reports as
/// supported (`VNRecognizeTextRequest.supportedRecognitionLanguages`).
/// English and Hebrew are prioritized when both are available, as
/// requested. `auto` means "let Vision pick".
public enum RecognitionLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case english
    case hebrew
    case french
    case german
    case italian
    case portuguese
    case russian
    case spanish
    case chineseSimplified
    case chineseTraditional
    case japanese
    case korean
    case arabic
    case hindi
    case ukrainian
    case dutch
    case polish

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Automatic Detection"
        case .english: return "English"
        case .hebrew: return "Hebrew"
        case .french: return "French"
        case .german: return "German"
        case .italian: return "Italian"
        case .portuguese: return "Portuguese"
        case .russian: return "Russian"
        case .spanish: return "Spanish"
        case .chineseSimplified: return "Chinese (Simplified)"
        case .chineseTraditional: return "Chinese (Traditional)"
        case .japanese: return "Japanese"
        case .korean: return "Korean"
        case .arabic: return "Arabic"
        case .hindi: return "Hindi"
        case .ukrainian: return "Ukrainian"
        case .dutch: return "Dutch"
        case .polish: return "Polish"
        }
    }

    /// The BCP-47 tag Vision expects, or `nil` for automatic detection.
    public var visionLanguageTag: String? {
        switch self {
        case .auto: return nil
        case .english: return "en-US"
        case .hebrew: return "he"
        case .french: return "fr-FR"
        case .german: return "de-DE"
        case .italian: return "it-IT"
        case .portuguese: return "pt-BR"
        case .russian: return "ru-RU"
        case .spanish: return "es-ES"
        case .chineseSimplified: return "zh-Hans"
        case .chineseTraditional: return "zh-Hant"
        case .japanese: return "ja-JP"
        case .korean: return "ko-KR"
        case .arabic: return "ar-SA"
        case .hindi: return "hi"
        case .ukrainian: return "uk-UA"
        case .dutch: return "nl-NL"
        case .polish: return "pl-PL"
        }
    }

    /// Script / direction hint for reading-order handling.
    public var isRightToLeft: Bool {
        switch self {
        case .hebrew, .arabic: return true
        default: return false
        }
    }

    /// Priority order used when several languages are available.
    /// English and Hebrew come first, as requested.
    public static let priorityOrder: [RecognitionLanguage] = [
        .english, .hebrew, .french, .german, .italian, .portuguese,
        .russian, .spanish, .chineseSimplified, .chineseTraditional,
        .japanese, .korean, .arabic, .hindi, .ukrainian, .dutch, .polish,
    ]

    /// Filter the known languages to those the installed Vision
    /// revision reports, keeping the priority order. `auto` is always
    /// available.
    public static func available(from visionSupportedTags: [String]) -> [RecognitionLanguage] {
        guard !visionSupportedTags.isEmpty else {
            // Vision returned nothing usable; offer the full list so
            // the user still has choices and failures stay graceful.
            return [.auto] + priorityOrder
        }
        let supported = Set(visionSupportedTags.map { $0.lowercased() })
        var result: [RecognitionLanguage] = [.auto]
        for language in priorityOrder {
            guard let tag = language.visionLanguageTag else { continue }
            // Accept an exact match or a bare language subtag match
            // (e.g. Vision reports "en" while we ask for "en-US").
            let bare = tag.split(separator: "-").first?.lowercased()
            if supported.contains(tag.lowercased()) || (bare.map { supported.contains($0) } ?? false) {
                result.append(language)
            }
        }
        return result
    }

    /// The best default when the stored preference is unavailable:
    /// English, then Hebrew, then Automatic.
    public static func preferredDefault(from availableLanguages: [RecognitionLanguage]) -> RecognitionLanguage {
        for candidate: RecognitionLanguage in [RecognitionLanguage.english, RecognitionLanguage.hebrew, RecognitionLanguage.auto] {
            if availableLanguages.contains(candidate) { return candidate }
        }
        return .auto
    }
}
