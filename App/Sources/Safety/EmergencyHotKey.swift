import AppKit
import Carbon.HIToolbox
import os

/// Global ⌃⌥⌘⎋ held for 3 s (pattern from Spikes/hotkey.swift). Carbon hot keys need no Accessibility permission.
@MainActor final class EmergencyHotKey {
    static let signature = OSType(0x47415A45)
    private let onTrigger: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var hold: Task<Void, Never>?

    init(onTrigger: @escaping () -> Void) { self.onTrigger = onTrigger }

    func register() {
        guard hotKey == nil else { return }
        var specs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        // Unretained: the app keeps this object for its whole lifetime.
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, me in
            guard let me, let event else { return noErr }
            // Other hot keys (HotKeyCenter) share this target: only answer for our own id.
            var id = EventHotKeyID()
            let got = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                        MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard got == noErr, id.signature == EmergencyHotKey.signature, id.id == 1 else { return OSStatus(eventNotHandledErr) }
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let key = Unmanaged<EmergencyHotKey>.fromOpaque(me).takeUnretainedValue()
            MainActor.assumeIsolated { key.handle(pressed: pressed) }
            return noErr
        }, 2, &specs, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let status = RegisterEventHotKey(UInt32(kVK_Escape), UInt32(controlKey | optionKey | cmdKey),
                                         EventHotKeyID(signature: Self.signature, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if installed != noErr || status != noErr {
            // The other two exits (long-press, URL) still work, but this must be loud.
            Logger(category: "safety").fault("emergency hot key unavailable: InstallEventHandler \(installed, privacy: .public), RegisterEventHotKey \(status, privacy: .public)")
        }
    }

    func unregister() {
        hold?.cancel(); hold = nil
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil; handler = nil
    }

    private func handle(pressed: Bool) {
        guard pressed else { hold?.cancel(); hold = nil; return }
        guard hold == nil else { return } // key repeat
        hold = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, !Task.isCancelled else { return }
            hold = nil
            // Still held? A missed release event must not turn a tap into an exit.
            let flags = CGEventSource.flagsState(.hidSystemState)
            let down = CGEventSource.keyState(.hidSystemState, key: CGKeyCode(kVK_Escape))
            if down && flags.contains(.maskControl) && flags.contains(.maskAlternate) && flags.contains(.maskCommand) { onTrigger() }
        }
    }
}
