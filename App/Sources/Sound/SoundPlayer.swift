import AppKit
import GazeCore
import os

/// Plays the heads-up, break start and break end sounds (spec §8.1). A missing or unreadable sound is silent and logged, never fatal.
@MainActor final class SoundPlayer: NSObject, NSSoundDelegate {
    private let log = Logger(category: "sound")
    private var playing: [SoundEvent: NSSound] = [:] // strong refs: NSSound stops if released mid-play
    private var previewing: NSSound?
    private var synthData: [SynthSound: Data] = [:] // WAV bytes cached; each play gets a fresh NSSound

    func play(_ event: SoundEvent, settings: SoundSettings, muted: Bool) {
        playing.removeValue(forKey: event)?.stop() // cut the previous one for this event
        guard !muted, let sound = make(settings.choice(for: event), volume: settings.volume, label: String(describing: event)) else { return }
        playing[event] = sound
        if !sound.play() { log.error("sound did not play for \(String(describing: event), privacy: .public)") }
    }

    /// The ▶︎ button: plays even when muted.
    func preview(_ choice: SoundChoice, volume: Double) {
        previewing?.stop()
        previewing = make(choice, volume: volume, label: "preview")
        _ = previewing?.play()
    }

    private func make(_ choice: SoundChoice, volume: Double, label: String) -> NSSound? {
        let sound: NSSound?
        switch choice {
        case .none: return nil
        case .system(let name): sound = (NSSound(named: NSSound.Name(name))?.copy() as? NSSound) // a copy: the named instance is shared
        case .file(let url): sound = NSSound(contentsOf: url, byReference: true)
        case .synth(let s): sound = NSSound(data: synthData[s] ?? { let d = SoundSynth.wav(s); synthData[s] = d; return d }())
        }
        guard let sound else { log.error("sound unavailable for \(label, privacy: .public): \(String(describing: choice), privacy: .private)"); return nil }
        sound.volume = Float(min(max(volume, 0), 1))
        sound.delegate = self
        return sound
    }

    nonisolated func sound(_ sound: NSSound, didFinishPlaying flag: Bool) {
        MainActor.assumeIsolated {
            playing = playing.filter { $0.value !== sound }
            if previewing === sound { previewing = nil }
        }
    }
}
