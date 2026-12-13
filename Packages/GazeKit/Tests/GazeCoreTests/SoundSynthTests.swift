import Foundation
import Testing
@testable import GazeCore

private func samples(_ d: Data) -> [Int16] {
    stride(from: 44, to: d.count, by: 2).map { Int16(bitPattern: UInt16(d[$0]) | UInt16(d[$0 + 1]) << 8) }
}
private func u32(_ d: Data, _ o: Int) -> Int { (0..<4).reduce(0) { $0 | Int(d[o + $1]) << (8 * $1) } }
private func u16(_ d: Data, _ o: Int) -> Int { Int(d[o]) | Int(d[o + 1]) << 8 }

@Test func wavHeaderIsValid() {
    let d = SoundSynth.wav(.chime)
    #expect(String(decoding: d[0..<4], as: UTF8.self) == "RIFF" && String(decoding: d[8..<12], as: UTF8.self) == "WAVE")
    #expect(String(decoding: d[12..<16], as: UTF8.self) == "fmt " && String(decoding: d[36..<40], as: UTF8.self) == "data")
    #expect(u16(d, 20) == 1 && u16(d, 22) == 1 && u32(d, 24) == 44_100 && u16(d, 34) == 16)
    #expect(u32(d, 40) == d.count - 44 && u32(d, 4) == d.count - 8)
}

@Test func soundsHaveFixedLengthAndDoNotClip() {
    let lengths: [SynthSound: Double] = [.chime: 1.6, .bloom: 1.4, .pebble: 0.4, .bell: 2.0, .gong: 2.0]
    for s in SynthSound.allCases {
        let x = samples(SoundSynth.wav(s))
        #expect(Double(x.count) / 44_100 == lengths[s]!, "\(s)")
        let peak = x.map { abs(Int($0)) }.max()!
        #expect(Double(peak) <= 0.8 * 32767 && Double(peak) > 0.7 * 32767, "\(s) peak \(peak)")
        #expect(abs(Int(x.last!)) < 50, "\(s) ends silent") // the fade-out
    }
}

@Test func synthIsDeterministic() {
    for s in SynthSound.allCases { #expect(SoundSynth.wav(s) == SoundSynth.wav(s)) }
}

@Test func soundsDiffer() {
    #expect(Set(SynthSound.allCases.map { SoundSynth.wav($0) }).count == SynthSound.allCases.count)
}

/// Guard test: the synthesised Codable already throws on an unknown raw value, and SoundSettings uses `try?` per sound.
@Test func unknownSynthFallsBack() throws {
    let json = #"{"breakStart": {"synth": {"_0": "kazoo"}}, "breakEnd": {"synth": {"_0": "gong"}}, "volume": 0.3}"#
    let s = try JSONDecoder().decode(SoundSettings.self, from: Data(json.utf8))
    #expect(s.breakStart == .system("Glass") && s.breakEnd == .synth(.gong) && s.volume == 0.3)
}

/// Guard test: same per-field `try?` in ReminderSettings, so one bad reminder sound keeps the reminder.
@Test func unknownSynthInReminderFallsBack() throws {
    let r = Reminder.posture
    var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as! [String: Any]
    json["sound"] = ["synth": ["_0": "kazoo"]]
    let back = try JSONDecoder().decode(Reminder.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(back.id == r.id && back.title == r.title && back.sound == .none && back.interval == r.interval)
}

@Test func synthChoiceRoundTrips() throws {
    var s = SoundSettings(); s.headsUp = .synth(.pebble)
    #expect(try JSONDecoder().decode(SoundSettings.self, from: JSONEncoder().encode(s)).headsUp == .synth(.pebble))
}
