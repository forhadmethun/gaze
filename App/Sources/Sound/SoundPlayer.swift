import AppKit
import GazeCore
import os

/// Plays the heads-up, break start and break end sounds (spec §8.1). A missing or unreadable sound is silent and logged, never fatal.
@MainActor final class SoundPlayer: NSObject, NSSoundDelegate {
    private let log = Logger(category: "sound")
    private var playing: [SoundEvent: NSSound] = [:] // strong refs: NSSound stops if released mid-play
    private var previewing: NSSound?

    func play(_ event: SoundEvent, settings: SoundSettings, muted: Bool) {
        playing.removeValue(forKey: event)?.stop() // cut the previous one for this event
        guard !muted, let sound = make(settings.choice(for: event), volume: settings.volume) else { return }
        playing[event] = sound
        if !sound.play() { log.error("sound did not play for \(String(describing: event), privacy: .public)") }
    }

    /// The ▶︎ button: plays even when muted.
    func preview(_ choice: SoundChoice, volume: Double) {
        previewing?.stop()
        previewing = make(choice, volume: volume)
        _ = previewing?.play()
    }

    private func make(_ choice: SoundChoice, volume: Double) -> NSSound? {
        let sound: NSSound?
        switch choice {
        case .none: return nil
        case .system(let name): sound = NSSound(named: NSSound.Name(name))
        case .file(let url): sound = NSSound(contentsOf: url, byReference: true)
        }
        guard let sound else { log.error("sound unavailable: \(String(describing: choice), privacy: .public)"); return nil }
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
