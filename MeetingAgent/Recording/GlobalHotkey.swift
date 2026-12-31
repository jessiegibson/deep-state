#if os(macOS)
import Foundation
import Carbon.HIToolbox

/// A system-wide hotkey, active whether or not the app is frontmost.
///
/// Carbon's `RegisterEventHotKey` rather than `NSEvent.addGlobalMonitorForEvents`:
/// the monitor API needs Accessibility permission, which is a second TCC prompt and
/// a poor trade for one shortcut. `RegisterEventHotKey` needs no permission and works
/// under App Sandbox. It is old API, but it is the supported route and has no modern
/// replacement.
///
/// The point is that it fires while the user is in Teams or Zoom. A shortcut that
/// only worked when this app was frontmost would be useless here: reaching the app
/// means leaving the thing worth capturing.
@MainActor
final class GlobalHotkey {

    /// ⌃⌘S. Avoids ⌘⇧3/4/5, which macOS owns for its own screen capture.
    static let defaultKeyCode = UInt32(kVK_ANSI_S)
    static let defaultModifiers = UInt32(controlKey | cmdKey)

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var onFire: (() -> Void)?

    /// Identifies our hotkey in the Carbon callback. 'DSSC' = Deep State SCreenshot.
    private static let signature: OSType = 0x44535343
    private static let id: UInt32 = 1

    var isRegistered: Bool { hotKeyRef != nil }

    /// Registers the hotkey. Returns false if the combination is already taken by
    /// another application — a non-fatal outcome: the in-app button still works.
    @discardableResult
    func register(keyCode: UInt32 = GlobalHotkey.defaultKeyCode,
                  modifiers: UInt32 = GlobalHotkey.defaultModifiers,
                  onFire: @escaping () -> Void) -> Bool {
        unregister()
        self.onFire = onFire

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))

        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return noErr }

            var firedID = EventHotKeyID()
            let status = GetEventParameter(event,
                                           EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID),
                                           nil,
                                           MemoryLayout<EventHotKeyID>.size,
                                           nil,
                                           &firedID)
            guard status == noErr,
                  firedID.signature == GlobalHotkey.signature,
                  firedID.id == GlobalHotkey.id else { return noErr }

            // The Carbon handler is not on the main actor. Hop before touching
            // anything the rest of this class owns.
            let box = Unmanaged<GlobalHotkey>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in box.onFire?() }
            return noErr
        }

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        var handler: EventHandlerRef?
        let handlerStatus = InstallEventHandler(GetApplicationEventTarget(),
                                                callback,
                                                1,
                                                &eventType,
                                                selfPtr,
                                                &handler)
        guard handlerStatus == noErr else {
            print("[GlobalHotkey] InstallEventHandler failed: \(handlerStatus)")
            self.onFire = nil
            return false
        }
        eventHandler = handler

        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.id)
        let registerStatus = RegisterEventHotKey(keyCode,
                                                 modifiers,
                                                 hotKeyID,
                                                 GetApplicationEventTarget(),
                                                 0,
                                                 &ref)
        guard registerStatus == noErr, ref != nil else {
            // eventHotKeyExists (-9878) means another app holds this combination.
            print("[GlobalHotkey] RegisterEventHotKey failed: \(registerStatus)")
            unregister()
            return false
        }
        hotKeyRef = ref
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
        onFire = nil
    }

    // No deinit: touching main-actor state from a nonisolated deinit is a concurrency
    // hazard, and this object is owned by the single long-lived MeetingManager
    // (REGRESSION_REGISTER L10), so it outlives every recording. `unregister()` is
    // called explicitly when a recording stops.

    /// Human-readable form of the default shortcut, for the UI.
    static var defaultDisplayName: String { "⌃⌘S" }
}
#endif
