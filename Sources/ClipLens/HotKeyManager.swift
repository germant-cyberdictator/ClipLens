import Foundation
import AppKit
import Carbon.HIToolbox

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

    private static let signature: FourCharCode = 0x434C4E53 // "CLNS"
    private static let hotKeyIDValue: UInt32 = 1

    public init() {}

    deinit {
        unregister()
    }

    /// Register (or re-register) the global shortcut.
    /// Returns `false` when the combination is already taken.
    @discardableResult
    public func register(keyCode: UInt32, modifiers: UInt32, handler: @escaping Handler) -> Bool {
        unregister()
        self.handler = handler

        var hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIDValue)
        let result = RegisterEventHotKey(
            UInt32(keyCode), carbonModifiers(from: modifiers), hotKeyID,
            GetCurrentEventTarget(), 0, &hotKeyRef
        )
        guard result == noErr else { return false }

        var eventType = EventTypeSpec(eventClass: kEventClassKeyboard,
                                      eventKind: kEventHotKeyPressed)
        // Capture `self` weakly in the C callback: the installed
        // handler is owned by the event manager, and a strong capture
        // would keep the manager alive forever.
        let installResult = InstallEventHandler(
            GetCurrentEventTarget(),
            { [weak self] _, event, _ in
                var pressedID = EventHotKeyID()
                let paramSize = MemoryLayout<EventHotKeyID>.size
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    &pressedID, paramSize, nil
                )
                guard err == noErr,
                      pressedID.signature == HotKeyManager.signature,
                      pressedID.id == HotKeyManager.hotKeyIDValue
                else { return noErr }
                DispatchQueue.main.async { self?.handler?() }
                return noErr
            },
            1, &eventType, nil, &eventHandlerRef
        )
        guard installResult == noErr else {
            unregister()
            return false
        }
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

    /// Convert ClipLensCore modifier bits to Carbon `EventModifiers`.
    private func carbonModifiers(from modifiers: UInt32) -> EventModifiers {
        var result: EventModifiers = 0
        if modifiers & 0x0001 != 0 { result |= controlKey }
        if modifiers & 0x0008 != 0 { result |= optionKey }
        if modifiers & 0x0020 != 0 { result |= shiftKey }
        if modifiers & 0x0040 != 0 { result |= cmdKey }
        return result
    }
}
