import Foundation

extension GazeSettings {
    public static func preset(_ id: PresetID) -> GazeSettings {
        var s = GazeSettings()
        s.preset = id
        switch id {
        case .balanced, .custom: break
        case .deepFocus: s.workInterval = 2700; s.shortBreak = 30; s.longBreak = 300; s.longEvery = 3
        case .eyeCare: s.workInterval = 900; s.shortBreak = 15; s.longBreak = 180; s.longEvery = 4
        case .wellness: s.workInterval = 1500; s.shortBreak = 45; s.longBreak = 300; s.longEvery = 2
        case .classicStretch: s.workInterval = 600; s.shortBreak = 20; s.longBreak = 300; s.longEvery = 3
        }
        return s
    }
}

extension GazeSettings {
    /// Sets `preset` to the preset whose work and break values these match, or `.custom` when none does.
    public func normalizedPreset() -> GazeSettings {
        func key(_ s: GazeSettings) -> [TimeInterval?] { [s.workInterval, s.shortBreak, s.longBreak, TimeInterval(s.longEvery)] }
        var s = self
        s.preset = PresetID.allCases.first { $0 != .custom && key(.preset($0)) == key(self) } ?? .custom
        return s
    }
}

extension GazeSettings {
    /// Only the work and break values change; everything else stays. Shared by the preset cards and onboarding.
    public mutating func applyPreset(_ id: PresetID) {
        let p = GazeSettings.preset(id)
        workInterval = p.workInterval; shortBreak = p.shortBreak
        longBreak = p.longBreak; longEvery = p.longEvery
        preset = id
    }
}
