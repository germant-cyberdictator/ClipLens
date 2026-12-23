import Foundation

/// Persisted user preferences.
///
/// Storage is plain `UserDefaults` behind a small protocol so the
/// logic can be tested with an in-memory store. Nothing here writes
/// any recognized text — only settings.
public struct ClipLensSettings: Sendable, Equatable {
    public var outputMode: OutputMode
    public var recognitionLanguage: RecognitionLanguage
    public var showDimensions: Bool
    public var launchAtLogin: Bool
    public var shortcutKeyCode: UInt32
    public var shortcutModifiers: UInt32

    public init(
        outputMode: OutputMode = .original,
        recognitionLanguage: RecognitionLanguage = .auto,
        showDimensions: Bool = true,
        launchAtLogin: Bool = false,
        shortcutKeyCode: UInt32 = 0x11,      // "T" on a US keyboard
        shortcutModifiers: UInt32 = 0x0049   // Control | Option | Command
    ) {
        self.outputMode = outputMode
        self.recognitionLanguage = recognitionLanguage
        self.showDimensions = showDimensions
        self.launchAtLogin = launchAtLogin
        self.shortcutKeyCode = shortcutKeyCode
        self.shortcutModifiers = shortcutModifiers
    }

    // MARK: - Carbon modifier flags (kept platform-independent)

    public static let modifierControl: UInt32 = 0x0001 // controlKey
    public static let modifierOption: UInt32 = 0x0008  // optionKey
    public static let modifierShift: UInt32 = 0x0020   // shiftKey
    public static let modifierCommand: UInt32 = 0x0040 // cmdKey

    /// The default global shortcut: Control + Option + Command + T.
    public static var defaultShortcut: (keyCode: UInt32, modifiers: UInt32) {
        (0x11, modifierControl | modifierOption | modifierCommand)
    }

    /// Human-readable rendering of a Carbon key code + modifiers.
    public func shortcutDescription(keyCode: UInt32, modifiers: UInt32) -> String {
        var parts: [String] = []
        if modifiers & Self.modifierControl != 0 { parts.append("⌃") }
        if modifiers & Self.modifierOption != 0 { parts.append("⌥") }
        if modifiers & Self.modifierShift != 0 { parts.append("⇧") }
        if modifiers & Self.modifierCommand != 0 { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined(separator: " ")
    }

    /// Map Carbon virtual key codes (kVK_* constants) to display names.
    /// Unknown codes render as "Key N" rather than being guessed.
    public static func keyName(for keyCode: UInt32) -> String {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 50: return "`"
        case 36: return "Return"
        case 48: return "Tab"
        case 49: return "Space"
        case 51: return "Delete"
        default: return "Key \(keyCode)"
        }
    }
}

// MARK: - Persistence

/// Minimal storage abstraction so settings can be tested in memory.
public protocol SettingsStore: Sendable {
    func value(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
}

public extension SettingsStore {
    func bool(forKey key: String, default defaultValue: Bool) -> Bool {
        guard let stored = value(forKey: key) as? Bool else { return defaultValue }
        return stored
    }

    func integer(forKey key: String, default defaultValue: Int) -> Int {
        guard let stored = value(forKey: key) as? Int else { return defaultValue }
        return stored
    }

    func string(forKey key: String, default defaultValue: String) -> String {
        guard let stored = value(forKey: key) as? String else { return defaultValue }
        return stored
    }
}

/// `UserDefaults`-backed store used by the app.
public final class UserDefaultsSettingsStore: SettingsStore, @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func value(forKey key: String) -> Any? {
        defaults.object(forKey: key)
    }

    public func set(_ value: Any?, forKey key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public func removeObject(forKey key: String) {
        defaults.removeObject(forKey: key)
    }
}

/// In-memory store for tests.
public final class InMemorySettingsStore: SettingsStore, @unchecked Sendable {
    private var storage: [String: Any] = [:]

    public init() {}

    public func value(forKey key: String) -> Any? { storage[key] }

    public func set(_ value: Any?, forKey key: String) {
        if let value {
            storage[key] = value
        } else {
            storage.removeValue(forKey: key)
        }
    }

    public func removeObject(forKey key: String) {
        storage.removeValue(forKey: key)
    }
}

/// Loads and saves `ClipLensSettings` through a `SettingsStore`.
public struct SettingsRepository: Sendable {
    public static let outputModeKey = "ClipLens.outputMode"
    public static let recognitionLanguageKey = "ClipLens.recognitionLanguage"
    public static let showDimensionsKey = "ClipLens.showDimensions"
    public static let launchAtLoginKey = "ClipLens.launchAtLogin"
    public static let shortcutKeyCodeKey = "ClipLens.shortcutKeyCode"
    public static let shortcutModifiersKey = "ClipLens.shortcutModifiers"

    private let store: SettingsStore

    public init(store: SettingsStore) {
        self.store = store
    }

    public func load() -> ClipLensSettings {
        let outputMode = OutputMode(rawValue: store.string(
            forKey: Self.outputModeKey, default: ClipLensSettings().outputMode.rawValue
        )) ?? .original
        let language = RecognitionLanguage(rawValue: store.string(
            forKey: Self.recognitionLanguageKey, default: ClipLensSettings().recognitionLanguage.rawValue
        )) ?? .auto
        return ClipLensSettings(
            outputMode: outputMode,
            recognitionLanguage: language,
            showDimensions: store.bool(forKey: Self.showDimensionsKey, default: true),
            launchAtLogin: store.bool(forKey: Self.launchAtLoginKey, default: false),
            shortcutKeyCode: UInt32(store.integer(
                forKey: Self.shortcutKeyCodeKey, default: Int(ClipLensSettings.defaultShortcut.keyCode)
            )),
            shortcutModifiers: UInt32(store.integer(
                forKey: Self.shortcutModifiersKey, default: Int(ClipLensSettings.defaultShortcut.modifiers)
            ))
        )
    }

    public func save(_ settings: ClipLensSettings) {
        store.set(settings.outputMode.rawValue, forKey: Self.outputModeKey)
        store.set(settings.recognitionLanguage.rawValue, forKey: Self.recognitionLanguageKey)
        store.set(settings.showDimensions, forKey: Self.showDimensionsKey)
        store.set(settings.launchAtLogin, forKey: Self.launchAtLoginKey)
        store.set(Int(settings.shortcutKeyCode), forKey: Self.shortcutKeyCodeKey)
        store.set(Int(settings.shortcutModifiers), forKey: Self.shortcutModifiersKey)
    }
}
