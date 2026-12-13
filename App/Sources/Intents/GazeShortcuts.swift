import AppIntents

struct GazeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TakeBreakIntent(), phrases: ["Take a break with \(.applicationName)"],
                    shortTitle: "Take a Break", systemImageName: "eye")
        AppShortcut(intent: PauseIntent(), phrases: ["Pause \(.applicationName)"],
                    shortTitle: "Pause", systemImageName: "pause.circle")
        AppShortcut(intent: ResumeIntent(), phrases: ["Resume \(.applicationName)"],
                    shortTitle: "Resume", systemImageName: "play.circle")
        AppShortcut(intent: GetStatusIntent(), phrases: ["\(.applicationName) status"],
                    shortTitle: "Status", systemImageName: "info.circle")
    }
}
