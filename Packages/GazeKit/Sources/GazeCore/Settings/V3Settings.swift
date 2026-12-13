import Foundation

public enum LeatherColor: String, Codable, CaseIterable, Sendable { case tan, oxblood, navy, forest, charcoal }

/// A procedural background texture. Rendered by `TextureRenderer` in GazeUI.
public enum TextureKind: Codable, Hashable, Sendable {
    case linen, cuttingMat, leather(LeatherColor), brushedMetal

    /// One entry per material; leather is listed once (colour is chosen separately).
    public static var gallery: [TextureKind] { [.linen, .cuttingMat, .leather(.tan), .brushedMetal] }

    public var title: String {
        switch self {
        case .linen: "Linen"
        case .cuttingMat: "Cutting mat"
        case .leather: "Leather"
        case .brushedMetal: "Brushed metal"
        }
    }
}

/// Lock the Mac when a scheduled or UI-started short/long break begins.
public enum LockOnBreak: String, Codable, CaseIterable, Sendable { case off, longOnly, all }

/// Where the lock-screen countdown pill sits (spike, `LOCKSCREEN_WIDGET` builds only).
public enum LockScreenWidgetPlacement: String, Codable, CaseIterable, Sendable { case underClock, abovePicture }

/// Which screen toasts and reminders appear on. `id` is the display's `CGDisplayCreateUUIDFromDisplayID` string.
public enum ScreenPin: Codable, Hashable, Sendable {
    case active
    case pinned(id: String, name: String)
}

/// Built-in synthesised sounds, rendered by `SoundSynth`.
public enum SynthSound: String, Codable, CaseIterable, Sendable {
    case chime, bloom, pebble, bell, gong

    public var title: String { rawValue.capitalized }
}
