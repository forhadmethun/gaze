import AppKit
import Carbon.HIToolbox
import GazeCore
import os

/// User-chosen global hot keys (Decision 8). Own Carbon handler and signature; the emergency key's
/// handler is separate and both pass on ids they don't own. Registered non-exclusive, as v1.
@MainActor final class HotKeyCenter {
    private static let signature = OSType(0x47415A48) // 'GAZH'
    private let log = Logger(category: "hotkeys")
    private unowned let engine: Engine
    private var handler: EventHandlerRef?
    private var refs: [EventHotKeyRef] = []

    init(engine: Engine) {
        self.engine = engine
        engine.onSettingsApplied = { [weak self] in self?.apply() }
    }

    /// Registers the chords in settings, replacing any earlier registration.
    func apply() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        installHandler()
        for (i, action) in HotKeyAction.allCases.enumerated() {
            guard let chord = engine.settings.automation.hotKeys[action]?.masked, hotKeyRejection(chord) == nil else { continue }
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(chord.keyCode, chord.modifiers, EventHotKeyID(signature: Self.signature, id: UInt32(i + 1)),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { log.error("hot key \(action.rawValue, privacy: .public) not registered: \(status, privacy: .public)") }
        }
        log.info("registered \(self.refs.count, privacy: .public) hot keys")
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, me in
            guard let me, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let got = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                        MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard got == noErr, id.signature == HotKeyCenter.signature else { return OSStatus(eventNotHandledErr) }
            let center = Unmanaged<HotKeyCenter>.fromOpaque(me).takeUnretainedValue()
            MainActor.assumeIsolated { center.fire(index: Int(id.id) - 1) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if status != noErr { log.error("InstallEventHandler failed: \(status, privacy: .public)") }
    }

    private func fire(index: Int) {
        guard HotKeyAction.allCases.indices.contains(index),
              let command = hotKeyCommand(HotKeyAction.allCases[index], state: engine.scheduler.state, snoozeOptions: engine.settings.snoozeOptions,
                                          plannedWarning: engine.scheduler.plannedWarning?.id)
        else { return }
        engine.send(command)
    }
}
