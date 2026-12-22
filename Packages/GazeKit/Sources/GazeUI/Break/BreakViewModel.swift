import GazeCore
import Foundation
import Observation

/// What the break screen shows. Shared by every display's panel, so all screens tick together.
@Observable @MainActor public final class BreakViewModel {
    public var info: BreakInfo
    /// Chosen once per break by `MessagePicker`, shared by every screen.
    public var headline: String
    public var idea: Idea?
    /// The quiet line under the idea; nil when switched off.
    public var encouragement: Encouragement?
    public var snoozeOptions: [TimeInterval]
    /// Background, dim and blur. A folder is already resolved to one image by the app.
    public var appearance = AppearanceSettings()
    /// Shown for 2 s after the break, before the panels fade out.
    public var welcomeBack = false
    public var onSkip: () -> Void = {}
    public var onEndEarly: () -> Void = {}
    public var onSnooze: (TimeInterval) -> Void = { _ in }
    public var onEmergency: () -> Void = {}

    public init(info: BreakInfo, headline: String, idea: Idea?, snoozeOptions: [TimeInterval]) {
        self.info = info; self.headline = headline; self.idea = idea; self.snoozeOptions = snoozeOptions
    }
}
