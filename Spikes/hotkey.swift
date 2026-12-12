// Throwaway spike: global ⌃⌥⌘⎋ held 3 s. Run: hotkey [--selftest]
import AppKit
import Carbon.HIToolbox

let selftest = CommandLine.arguments.contains("--selftest")
nonisolated(unsafe) var holdTimer: Timer?

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

var ref: EventHotKeyRef?
var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
var specs = [
    EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
    EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
]
_ = spec

InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
    let kind = GetEventKind(event)
    if kind == UInt32(kEventHotKeyPressed) {
        guard holdTimer == nil else { return noErr } // ignore repeats
        print("PRESSED")
        holdTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { _ in
            holdTimer = nil
            let flags = CGEventSource.flagsState(.hidSystemState)
            let down = CGEventSource.keyState(.hidSystemState, key: 0x35)
            if down && flags.contains(.maskControl) && flags.contains(.maskAlternate) && flags.contains(.maskCommand) {
                print("HELD")
            } else {
                print("timer fired but not held: key=\(down) flags=\(flags.rawValue)")
            }
        }
    } else if kind == UInt32(kEventHotKeyReleased) {
        holdTimer?.invalidate(); holdTimer = nil
        print("RELEASED")
    }
    return noErr
}, 2, &specs, nil, nil)

let status = RegisterEventHotKey(UInt32(kVK_Escape), UInt32(controlKey | optionKey | cmdKey),
                                 EventHotKeyID(signature: OSType(0x47415A45), id: 1),
                                 GetApplicationEventTarget(), 0, &ref)
print("RegisterEventHotKey OSStatus=\(status)")

if selftest {
    let flags = CGEventSource.flagsState(.hidSystemState)
    let down = CGEventSource.keyState(.hidSystemState, key: 0x35)
    print("flagsState=\(flags.rawValue) keyState(esc)=\(down) (callable, no prompt)")
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { exit(status == noErr ? 0 : 1) }
} else {
    print("Hold ⌃⌥⌘⎋ ... Ctrl-C to quit")
}
app.run()
