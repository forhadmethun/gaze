import Foundation

/// Additive synthesis of the built-in sound pack: 16-bit mono PCM WAV, fixed length per sound, deterministic.
public enum SoundSynth {
    private struct Partial { var hz: Double, amp: Double, decay: Double, start = 0.0, attack = 0.005 }
    private static let fade = 0.15 // fade-out at the end of every sound
    private static let peak = 0.8

    private static func recipe(_ s: SynthSound) -> (seconds: Double, partials: [Partial]) {
        switch s {
        case .chime:
            (1.6, [Partial(hz: 1046.5, amp: 1, decay: 0.9), Partial(hz: 2093, amp: 0.35, decay: 0.9), Partial(hz: 3136, amp: 0.15, decay: 0.9)])
        case .bloom:
            (1.4, [Partial(hz: 523.3, amp: 1, decay: 0.7, attack: 0.03), Partial(hz: 784, amp: 1, decay: 0.7, start: 0.12, attack: 0.03)])
        case .pebble:
            (0.4, [Partial(hz: 1568, amp: 1, decay: 0.12), Partial(hz: 2350, amp: 0.3, decay: 0.12)])
        case .bell: // inharmonic top partial
            (2.0, [Partial(hz: 659.3, amp: 1, decay: 1.4), Partial(hz: 1318.5, amp: 0.5, decay: 1.4), Partial(hz: 1781, amp: 0.25, decay: 1.4)])
        case .gong:
            (2.0, [Partial(hz: 98, amp: 1, decay: 1.8, attack: 0.06), Partial(hz: 196, amp: 0.6, decay: 1.8, attack: 0.06),
                   Partial(hz: 293.7, amp: 0.35, decay: 1.8, attack: 0.06), Partial(hz: 466, amp: 0.2, decay: 1.8, attack: 0.06)])
        }
    }

    public static func wav(_ s: SynthSound, sampleRate: Int = 44_100) -> Data {
        let (seconds, partials) = recipe(s)
        let n = Int((seconds * Double(sampleRate)).rounded())
        var x = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / Double(sampleRate)
            var v = 0.0
            for p in partials where t >= p.start {
                let u = t - p.start
                v += p.amp * sin(2 * .pi * p.hz * u) * exp(-u / p.decay) * min(1, u / p.attack)
            }
            x[i] = v * min(1, (seconds - t) / fade)
        }
        let scale = peak / max(x.map { abs($0) }.max() ?? 1, 1e-9)
        var pcm = Data(capacity: 44 + n * 2)
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { pcm.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { pcm.append(contentsOf: $0) } }
        pcm.append(contentsOf: Array("RIFF".utf8)); u32(36 + n * 2); pcm.append(contentsOf: Array("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(sampleRate); u32(sampleRate * 2); u16(2); u16(16)
        pcm.append(contentsOf: Array("data".utf8)); u32(n * 2)
        for v in x { u16(Int(UInt16(bitPattern: Int16(v * scale * 32767)))) } // truncates toward zero: stays under 0.8 full scale
        return pcm
    }
}
