import Foundation
import AppKit
import Carbon
import ClipLensCore

/// Global hotkey registration via Carbon `RegisterEventHotKey`.
///
/// Carbon hotkeys need no Accessibility permission, unlike CGEvent
/// taps. The handler fires on the main run loop; ClipLens forwards
/// the event to its delegate and never touches UI from there.
public final class HotKeyManager {

    public typealias Handler = () -> Void

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var handler: Handler?

    private static let signature: OSType = 0x434C4E53 // "CLNS"
    private static let hotKeyIDValue: UInt32 = 1

    public init() {}

    deinit {
        unregister()
    }

    /// Register (or re-register) the global shortcut.
    ///
    /// The new registration is attempted *before* the previous one is
    /// torn down, so a failed replacement (combination already taken)
    /// preserves the previously registered shortcut instead of
    /// leaving the app with no hotkey at all. Returns `false` when
    /// the combination is already taken.
    @discardableResult
    public func register(keyCode: UInt32, modifiers: UInt32, handler: @escaping Handler) -> Bool {
        var newHotKeyRef: EventHotKeyRef?
        var newHandlerRef: EventHandlerRef?

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIDValue)
        let result = RegisterEventHotKey(
            UInt32(keyCode), carbonModifiers(from: modifiers), hotKeyID,
            GetApplicationEventTarget(), 0, &newHotKeyRef
        )
        guard result == noErr, newHotKeyRef != nil else { return false }

        var eventType = EventTypeSpec(eventClass: UInt32(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        // Capture `self` weakly in the C callback: the installed
        // handler is owned by the event manager, and a strong capture
        // would keep the manager alive forever.
        let installResult = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let owner = Unmanaged<HotKeyManager>.fromOpaque(context).takeUnretainedValue()
                var pressedID = EventHotKeyID()
                let paramSize = MemoryLayout<EventHotKeyID>.size
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil, paramSize, nil, &pressedID
                )
                guard err == noErr,
                      pressedID.signature == HotKeyManager.signature,
                      pressedID.id == HotKeyManager.hotKeyIDValue
                else { return OSStatus(eventNotHandledErr) }
                DispatchQueue.main.async { [weak owner] in owner?.handler?() }
                return noErr
            },
            1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &newHandlerRef
        )
        guard installResult == noErr, newHandlerRef != nil else {
            if let newHotKeyRef { UnregisterEventHotKey(newHotKeyRef) }
            return false
        }

        // New registration succeeded: swap it in and tear the old
        // one down.
        if let oldHotKeyRef = hotKeyRef {
            UnregisterEventHotKey(oldHotKeyRef)
        }
        if let oldHandlerRef = eventHandlerRef {
            RemoveEventHandler(oldHandlerRef)
        }
        self.hotKeyRef = newHotKeyRef
        self.eventHandlerRef = newHandlerRef
        self.handler = handler
        return true
    }

    public func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    /// Convert ClipLensCore modifier bits to Carbon `EventModifiers`
    /// (`UInt16`, not `UInt32`). The Carbon overlay exposes the
    /// individual modifier flags as `Int` constants, so set the raw
    /// bits directly instead of relying on their types.
    private func carbonModifiers(from modifiers: UInt32) -> UInt32 {
        var result: UInt32 = 0
        if modifiers & ClipLensSettings.modifierControl != 0 { result |= UInt32(controlKey) }
        if modifiers & ClipLensSettings.modifierOption != 0 { result |= UInt32(optionKey) }
        if modifiers & ClipLensSettings.modifierShift != 0 { result |= UInt32(shiftKey) }
        if modifiers & ClipLensSettings.modifierCommand != 0 { result |= UInt32(cmdKey) }
        return result
    }
}
