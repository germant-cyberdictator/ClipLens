import Foundation

/// The user's preferences. Recognized text is never stored.
public struct ClipLensSettings: Equatable, Sendable {
    public var outputMode = OutputMode.original
    public var language = RecognitionLanguage.automatic
    public var showDimensions = true
    public var textShortcut = Shortcut.standard
    /// Capture Code has no shortcut until the user picks one.
    public var codeShortcut: Shortcut?

    public init() {}
}

/// The part of `UserDefaults` that settings need, so tests can run in memory.
public protocol SettingsStore {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: SettingsStore {}

/// Loads and saves settings. Damaged or unknown values fall back to defaults.
public struct SettingsRepository {
    enum Key {
        static let outputMode = "ClipLens.outputMode"
        static let language = "ClipLens.recognitionLanguage"
        static let showDimensions = "ClipLens.showDimensions"
        static let textShortcut = "ClipLens.shortcutKeyCode"
        static let textModifiers = "ClipLens.shortcutModifiers"
        static let codeShortcut = "ClipLens.codeShortcutKeyCode"
        static let codeModifiers = "ClipLens.codeShortcutModifiers"
        static let hasLaunched = "ClipLens.hasLaunched"
    }

    private let store: SettingsStore

    public init(store: SettingsStore) {
        self.store = store
    }

    public func load() -> ClipLensSettings {
        var settings = ClipLensSettings()
        if let mode = (store.object(forKey: Key.outputMode) as? String).flatMap(OutputMode.init(rawValue:)) {
            settings.outputMode = mode
        }
        if let language = store.object(forKey: Key.language) as? String, !language.isEmpty {
            settings.language = RecognitionLanguage(saved: language)
        }
        if let show = store.object(forKey: Key.showDimensions) as? Bool {
            settings.showDimensions = show
        }
        if let shortcut = shortcut(Key.textShortcut, Key.textModifiers) {
            settings.textShortcut = shortcut
        }
        settings.codeShortcut = shortcut(Key.codeShortcut, Key.codeModifiers)
        return settings
    }

    public func save(_ settings: ClipLensSettings) {
        store.set(settings.outputMode.rawValue, forKey: Key.outputMode)
        store.set(settings.language.id, forKey: Key.language)
        store.set(settings.showDimensions, forKey: Key.showDimensions)
        save(settings.textShortcut, Key.textShortcut, Key.textModifiers)
        save(settings.codeShortcut, Key.codeShortcut, Key.codeModifiers)
    }

    /// True once, the first time ClipLens runs for this user.
    public func isFirstLaunch() -> Bool {
        guard store.object(forKey: Key.hasLaunched) == nil else { return false }
        store.set(true, forKey: Key.hasLaunched)
        return true
    }

    private func shortcut(_ keyCode: String, _ modifiers: String) -> Shortcut? {
        guard let key = (store.object(forKey: keyCode) as? Int).flatMap({ UInt32(exactly: $0) }), key < 128,
              let flags = (store.object(forKey: modifiers) as? Int).flatMap({ UInt32(exactly: $0) })
        else { return nil }
        let shortcut = Shortcut(keyCode: key, modifiers: Shortcut.Modifiers(rawValue: flags))
        return shortcut.isUsable ? shortcut : nil
    }

    private func save(_ shortcut: Shortcut?, _ keyCode: String, _ modifiers: String) {
        store.set(shortcut.map { Int($0.keyCode) }, forKey: keyCode)
        store.set(shortcut.map { Int($0.modifiers.rawValue) }, forKey: modifiers)
    }
}
