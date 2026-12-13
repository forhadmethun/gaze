import Foundation
import GazeCore
import os

/// `gaze://` commands (`gaze-dev://` in Debug). Values are clamped here or by the scheduler: URLs come from any app.
@MainActor enum URLCommandHandler {
    private static let log = Logger(category: "url")

    static func handle(_ url: URL, engine: Engine) {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func number(_ name: String) -> Double? { query.first { $0.name == name }?.value.flatMap(Double.init).flatMap { $0.isFinite ? $0 : nil } }
        log.info("url \(url.absoluteString, privacy: .public)")
        switch ((url.host() ?? "").lowercased(), url.path()) {
        case ("emergency", _): engine.emergencyExit()
        case ("break", _):
            if let s = number("seconds") { engine.send(.customBreak(s, .url)) } else { engine.send(plainBreakCommand(.startNextBreak(.url), plannedWarning: engine.scheduler.plannedWarning?.id)) }
        case ("pause", _):
            if let m = number("minutes") { engine.send(.pause(.minutes(Int(min(max(m, 1), 1440))))) } else { engine.send(.pause(.indefinitely)) }
        case ("resume", _): engine.send(.resume)
        case ("settings", _): SettingsWindowController.shared.show() // opens the window only; URLs never change settings
        case ("status", _): log.info("status \(engine.scheduler.state.phase, privacy: .public)") // the full state can carry calendar titles and app names
        case ("presenting", _):
            switch query.first(where: { $0.name == "on" })?.value?.lowercased() {
            case "1", "true", "yes": engine.presenting.isOn = true
            case "0", "false", "no": engine.presenting.isOn = false
            default: log.error("presenting needs on=1|0: \(url.absoluteString, privacy: .public)")
            }
        #if DEBUG
        case ("debug", "/break"): engine.send(.customBreak(number("seconds") ?? 10, .demo)) // demo range 5…60 s
        case ("debug", "/hang"): hang(seconds: number("seconds") ?? 10)
        case ("debug", "/short"): engine.shortTimers = query.first { $0.name == "on" }?.value != "0" // same as the Debug menu toggle
        case ("debug", "/intent"): runIntent(query.first { $0.name == "name" }?.value ?? "", minutes: number("minutes").map { Int(min(max($0, 1), 1440)) }) // exercises the same perform() Shortcuts calls
        #endif
        default: log.error("unknown url command \(url.absoluteString, privacy: .public)")
        }
    }

    #if DEBUG
    private static func runIntent(_ name: String, minutes: Int?) {
        Task { @MainActor in
            do {
                switch name {
                case "pause": let i = PauseIntent(); i.minutes = minutes; _ = try await i.perform()
                case "resume": _ = try await ResumeIntent().perform()
                case "start": _ = try await StartIntent().perform()
                case "stop": _ = try await StopIntent().perform()
                case "skip": _ = try await SkipNextIntent().perform()
                case "status": let text = try IntentBridge.requireEngine().statusText(); log.info("intent status: \(text, privacy: .public)")
                default: log.error("unknown debug intent \(name, privacy: .public)")
                }
            } catch { log.error("debug intent \(name, privacy: .public) failed: \(error.localizedDescription, privacy: .public)") }
        }
    }

    /// Blocks the main thread so the watchdog can be tested.
    static func hang(seconds: Double) {
        log.info("hanging main thread for \(seconds, privacy: .public) s")
        Thread.sleep(forTimeInterval: min(max(seconds, 1), 30))
    }
    #endif
}
