import Carbon
import ClipLensCore
import Foundation

enum HotKeyAction: Hashable {
    case captureText
    case captureCode
    /// Escape, only while a selection is on screen.
    case cancelSelection
}

enum HotKeyError: LocalizedError {
    case taken
    case refused(OSStatus)

    var errorDescription: String? {
        switch self {
        case .taken: return "Another app is using it."
        case .refused(let status): return "macOS refused it (error \(status))."
        }
    }
}

/// "CLNS", tells this app's hot keys apart from others.
private let signature: OSType = 0x434C_4E53

/// System-wide shortcuts.
///
/// Carbon hot keys are the only way to get these without Accessibility
/// access. macOS delivers them no matter which app is active.
@MainActor
final class HotKeyManager {
    private struct Registration {
        let id: UInt32
        let shortcut: Shortcut
        let reference: EventHotKeyRef
    }

    var onPress: (HotKeyAction) -> Void = { _ in }

    private var registrations: [HotKeyAction: Registration] = [:]
    private var lastID: UInt32 = 0
    private var eventHandler: EventHandlerRef?

    /// Makes `shortcut` trigger `action`. When this fails, the shortcut that
    /// triggered it before keeps working.
    func register(_ shortcut: Shortcut, for action: HotKeyAction) throws {
        guard registrations[action]?.shortcut != shortcut else { return }
        try installEventHandler()

        lastID += 1
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.carbonModifiers,
            EventHotKeyID(signature: signature, id: lastID),
            GetEventDispatcherTarget(), OptionBits(kEventHotKeyExclusive), &reference)
        guard status == noErr, let reference else {
            throw status == OSStatus(eventHotKeyExistsErr) ? HotKeyError.taken : HotKeyError.refused(status)
        }
        unregister(action)
        registrations[action] = Registration(id: lastID, shortcut: shortcut, reference: reference)
    }

    func unregister(_ action: HotKeyAction) {
        if let registration = registrations.removeValue(forKey: action) {
            UnregisterEventHotKey(registration.reference)
        }
    }

    /// Whether macOS itself reacts to this combination, such as ⇧⌘4.
    static func isUsedByMacOS(_ shortcut: Shortcut) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let entries = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return entries.contains { entry in
            guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
                  let keyCode = entry[kHISymbolicHotKeyCode] as? Int,
                  let modifiers = entry[kHISymbolicHotKeyModifiers] as? Int else { return false }
            return shortcut == Shortcut(keyCode: UInt32(truncatingIfNeeded: keyCode),
                                        carbonModifiers: UInt32(truncatingIfNeeded: modifiers))
        }
    }

    private func installEventHandler() throws {
        guard eventHandler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The handler outlives every caller: this object exists as long as the app.
        let status = InstallEventHandler(
            GetEventDispatcherTarget(), handleHotKeyEvent, 1, &type,
            Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard status == noErr else { throw HotKeyError.refused(status) }
    }

    fileprivate func pressed(id: UInt32) {
        // A key that was unregistered a moment ago can still have an event under way.
        guard let action = registrations.first(where: { $0.value.id == id })?.key else { return }
        onPress(action)
    }
}

/// Carbon calls this on the main thread.
private func handleHotKeyEvent(
    _: EventHandlerCallRef?, event: EventRef?, context: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let context else { return OSStatus(eventNotHandledErr) }
    var hotKey = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
        MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
    guard status == noErr, hotKey.signature == signature else { return OSStatus(eventNotHandledErr) }

    let id = hotKey.id
    let manager = Unmanaged<HotKeyManager>.fromOpaque(context).takeUnretainedValue()
    // Leave Carbon's handler first. Reacting may unregister this very key.
    DispatchQueue.main.async { manager.pressed(id: id) }
    return noErr
}
