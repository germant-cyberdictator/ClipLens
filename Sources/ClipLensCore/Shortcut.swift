/// A key combination, identified by the physical key and its modifiers.
public struct Shortcut: Hashable, Sendable, CustomStringConvertible {

    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        // These values are stored in the user's preferences. Keep them.
        public static let control = Modifiers(rawValue: 0x01)
        public static let option = Modifiers(rawValue: 0x08)
        public static let shift = Modifiers(rawValue: 0x20)
        public static let command = Modifiers(rawValue: 0x40)
    }

    public var keyCode: UInt32
    public var modifiers: Modifiers

    public init(keyCode: UInt32, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Control + Option + Command + T.
    public static let standard = Shortcut(keyCode: 17, modifiers: [.control, .option, .command])
    public static let escape = Shortcut(keyCode: 53, modifiers: [])

    // MARK: - Carbon

    private static let carbonFlags: [(Modifiers, UInt32)] = [
        (.command, 0x0100), (.shift, 0x0200), (.option, 0x0800), (.control, 0x1000),
    ]

    /// The modifiers as Carbon's hot key functions expect them.
    public var carbonModifiers: UInt32 {
        Self.carbonFlags.reduce(0) { modifiers.contains($1.0) ? $0 | $1.1 : $0 }
    }

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.init(keyCode: keyCode, modifiers: Self.carbonFlags.reduce(into: []) {
            if carbonModifiers & $1.1 != 0 { $0.insert($1.0) }
        })
    }

    // MARK: - Choosing a shortcut

    /// Whether this can be a global shortcut without swallowing ordinary typing.
    public var isUsable: Bool {
        Self.functionKeys[keyCode] != nil || !modifiers.isDisjoint(with: [.control, .option, .command])
    }

    /// Why this combination would get in the way system-wide, or nil when it
    /// is a sensible choice.
    public var problem: String? {
        if !isUsable { return "Include Control, Option or Command." }
        if Self.functionKeys[keyCode] != nil { return nil }
        if modifiers == .command || modifiers == .control {
            return "Apps use \(description) themselves. Add another modifier."
        }
        return nil
    }

    // MARK: - Showing a shortcut

    public var description: String { description(keyName: nil) }

    /// - Parameter keyName: What the key prints on the user's keyboard
    ///   layout. US names are used when it is nil.
    public func description(keyName: String?) -> String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + name(keyName)
    }

    private func name(_ keyName: String?) -> String {
        if let number = Self.functionKeys[keyCode] { return "F\(number)" }
        if let special = Self.specialKeys[keyCode] { return special.name }
        return (keyName ?? Self.printedKeys[keyCode])?.uppercased() ?? "Key \(keyCode)"
    }

    /// The value for `NSMenuItem.keyEquivalent`, or nil when a menu cannot
    /// show this key.
    public func menuKeyEquivalent(keyName: String?) -> String? {
        if let number = Self.functionKeys[keyCode] {
            return Unicode.Scalar(0xF703 + UInt32(number)).map { String(Character($0)) }
        }
        if let special = Self.specialKeys[keyCode] { return special.keyEquivalent }
        return (keyName ?? Self.printedKeys[keyCode])?.lowercased()
    }

    /// Whether the label on this key depends on the keyboard layout.
    public var hasPrintedName: Bool {
        Self.functionKeys[keyCode] == nil && Self.specialKeys[keyCode] == nil
    }

    private static let functionKeys: [UInt32: Int] = [
        122: 1, 120: 2, 99: 3, 118: 4, 96: 5, 97: 6, 98: 7, 100: 8, 101: 9, 109: 10,
        103: 11, 111: 12, 105: 13, 107: 14, 113: 15, 106: 16, 64: 17, 79: 18, 80: 19, 90: 20,
    ]

    private static let specialKeys: [UInt32: (name: String, keyEquivalent: String?)] = [
        36: ("↩", "\r"), 48: ("⇥", "\t"), 49: ("Space", " "), 51: ("⌫", "\u{8}"),
        53: ("⎋", "\u{1B}"), 117: ("⌦", "\u{F728}"), 76: ("⌤", "\u{3}"),
        115: ("↖", "\u{F729}"), 119: ("↘", "\u{F72B}"), 116: ("⇞", "\u{F72C}"), 121: ("⇟", "\u{F72D}"),
        123: ("←", "\u{F702}"), 124: ("→", "\u{F703}"), 125: ("↓", "\u{F701}"), 126: ("↑", "\u{F700}"),
    ]

    /// Labels on a US keyboard. Codes 65 to 92 are the numeric keypad.
    private static let printedKeys: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 10: "§",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3",
        21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0", 30: "]",
        31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
        42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 50: "`",
        65: ".", 67: "*", 69: "+", 75: "/", 78: "-", 81: "=", 82: "0", 83: "1", 84: "2", 85: "3",
        86: "4", 87: "5", 88: "6", 89: "7", 91: "8", 92: "9",
    ]
}
