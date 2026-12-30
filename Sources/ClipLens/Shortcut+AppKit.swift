import AppKit
import Carbon
import ClipLensCore
import CoreServices

extension Shortcut {
    @MainActor init(_ event: NSEvent) {
        self.init(keyCode: UInt32(event.keyCode), modifiers: Modifiers(event.modifierFlags))
    }

    /// The shortcut as labeled on the user's keyboard.
    @MainActor var displayName: String { description(keyName: printedName) }

    /// The key to show next to a menu item, empty when menus cannot show it.
    @MainActor var menuKey: String { menuKeyEquivalent(keyName: printedName) ?? "" }

    @MainActor private var printedName: String? {
        hasPrintedName ? KeyboardLayout.character(for: keyCode) : nil
    }
}

extension Shortcut.Modifiers {
    private static let counterparts: [(Shortcut.Modifiers, NSEvent.ModifierFlags)] = [
        (.control, .control), (.option, .option), (.shift, .shift), (.command, .command),
    ]

    init(_ flags: NSEvent.ModifierFlags) {
        self = Self.counterparts.reduce(into: []) { if flags.contains($1.1) { $0.insert($1.0) } }
    }

    var eventFlags: NSEvent.ModifierFlags {
        Self.counterparts.reduce(into: []) { if contains($1.0) { $0.insert($1.1) } }
    }
}

private enum KeyboardLayout {
    /// What a key types without modifiers. A shortcut belongs to a physical
    /// key, so its label depends on the layout: A on a US keyboard is Q on a
    /// French one. While a layout without Latin letters is active, such as
    /// Hebrew, this uses the Latin layout that menus fall back to as well.
    @MainActor static func character(for keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data

        let capacity = 4
        var characters = [UniChar](repeating: 0, count: capacity)
        var length = 0
        var deadKeys: UInt32 = 0
        let status = layout.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self),
                UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, capacity, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return text.isEmpty ? nil : text
    }
}
