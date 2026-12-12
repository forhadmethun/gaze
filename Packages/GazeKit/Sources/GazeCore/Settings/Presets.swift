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
