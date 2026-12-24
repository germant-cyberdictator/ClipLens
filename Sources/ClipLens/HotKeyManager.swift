import AppKit
import Carbon
import ClipLensCore

/// One Carbon event handler for the application's lifetime. Swap only the key.
final class HotKeyManager {
    private var ref: EventHotKeyRef?
    private var listener: EventHandlerRef?
    private var binding: (key: UInt32, mods: UInt32)?
    private var sequence: UInt32 = 0
    private static let signature: OSType = 0x434C4E53
    var onPress: (() -> Void)?
    private(set) var failure: String?
    var isRegistered: Bool { ref != nil }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let listener { RemoveEventHandler(listener) }
    }

    private func listen() -> OSStatus {
        if listener != nil { return noErr }
        var type = EventTypeSpec(eventClass: UInt32(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        return InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<HotKeyManager>.fromOpaque(context).takeUnretainedValue()
            var key = EventHotKeyID()
            // Classic form: pass the destination buffer as the data
            // argument. The trailing-ioData overload can leave `key`
            // zeroed when `data` is nil, which made the signature/id
            // guard below fail and silently swallow every hotkey.
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), &key,
                MemoryLayout<EventHotKeyID>.size, nil)
            guard status == noErr, key.signature == HotKeyManager.signature,
                  key.id == owner.sequence else { return OSStatus(eventNotHandledErr) }
            ClipLensDiagnostics.shortcutCallbackReceived()
            DispatchQueue.main.async { [weak owner] in owner?.onPress?() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &listener)
    }

    func register(keyCode: UInt32, modifiers: UInt32) -> Bool {
        precondition(Thread.isMainThread)
        failure = nil
        if binding?.key == keyCode, binding?.mods == modifiers {
            ClipLensDiagnostics.shortcutRegistered()
            return true
        }
        let status = listen()
        guard status == noErr else {
            failure = "Could not start the shortcut handler (\(status))."
            ClipLensDiagnostics.shortcutRegistrationFailed(failure ?? "unknown")
            return false
        }
        var flags: UInt32 = 0
        if modifiers & ClipLensSettings.modifierControl != 0 { flags |= UInt32(controlKey) }
        if modifiers & ClipLensSettings.modifierOption != 0 { flags |= UInt32(optionKey) }
        if modifiers & ClipLensSettings.modifierCommand != 0 { flags |= UInt32(cmdKey) }
        guard flags != 0 else {
            failure = "Include Control, Option or Command."
            ClipLensDiagnostics.shortcutRegistrationFailed(failure ?? "unknown")
            return false
        }
        if modifiers & ClipLensSettings.modifierShift != 0 { flags |= UInt32(shiftKey) }
        let next = sequence &+ 1
        var candidate: EventHotKeyRef?
        let result = RegisterEventHotKey(keyCode, flags,
            EventHotKeyID(signature: Self.signature, id: next), GetApplicationEventTarget(),
            UInt32(kEventHotKeyExclusive), &candidate)
        guard result == noErr, let candidate else {
            failure = result == OSStatus(eventHotKeyExistsErr)
                ? "Shortcut in use. Try another combination."
                : "Shortcut registration failed (\(result))."
            ClipLensDiagnostics.shortcutRegistrationFailed(failure ?? "unknown")
            return false
        }
        if let ref { UnregisterEventHotKey(ref) }
        ref = candidate
        sequence = next
        binding = (keyCode, modifiers)
        ClipLensDiagnostics.shortcutRegistered()
        return true
    }
}
