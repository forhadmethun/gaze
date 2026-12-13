import Foundation
import GazeCore
import GazeSignals
import os

/// The 1 Hz loop: signals, then scheduler, then effects. Owns persistence of the scheduler state.
@MainActor final class Engine {
    private(set) var scheduler: Scheduler
    private(set) var settings: GazeSettings
    private let stateStore: StateStore
    private let hub: SignalHub
    private let runner: EffectRunner
    private static let log = Logger(category: "engine")
    private var timer: DispatchSourceTimer?
    private var uncleanExits: [Date]
    private var lastSave: TimeInterval = 0
    private var napGuard: NSObjectProtocol?

    #if DEBUG
    /// Debug menu: work 30 s, break 10 s, toast 10 s ahead, kept in memory only. Never compiled into Release.
    var shortTimers = false {
        didSet {
            var s = settings
            if shortTimers { s.workInterval = 30; s.shortBreak = 10; s.warnLead = 10 }
            run(scheduler.apply(settings: s, at: input(), unclamped: shortTimers))
        }
    }

    /// The interval the ring is measured against.
    var workInterval: TimeInterval { shortTimers ? 30 : settings.workInterval }
    /// What the toast ring is measured against.
    var warnLead: TimeInterval { shortTimers ? 10 : settings.warnLead }
    #else
    var workInterval: TimeInterval { settings.workInterval }
    var warnLead: TimeInterval { settings.warnLead }
    #endif

    /// Monotonic seconds from a fixed reference. ContinuousClock keeps counting through sleep, which away accounting needs.
    nonisolated static func mono() -> TimeInterval { MonoClock.now() }

    init(settings settingsStore: SettingsStore, state stateStore: StateStore, hub: SignalHub, runner: EffectRunner) {
        let settings = settingsStore.load()
        let now = TickInput(mono: Self.mono(), wall: Date())
        let stored = stateStore.load()
        let (decision, exits) = decideLaunch(stored: stored, now: now.wall, shortBreak: settings.shortBreak)
        if case .abandonBreak(let outcome) = decision, let info = stored?.snapshot.breakInfo {
            // shortcut: v1 has no stats store yet, so the abandoned break is only logged.
            Self.log.info("launch abandoned a \(info.kind.rawValue, privacy: .public) break: \(String(describing: outcome), privacy: .public)")
        }
        Self.log.info("launch decision \(String(describing: decision), privacy: .public)")
        self.settings = settings
        self.stateStore = stateStore
        self.hub = hub
        self.runner = runner
        uncleanExits = exits
        scheduler = Scheduler(settings: settings, calendar: .current, now: now, launch: decision)
        save(cleanExit: false)
    }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tick() } }
        t.resume()
        timer = t
        updateNapGuard()
    }

    func send(_ command: Command) { run(scheduler.handle(command, at: input())) }

    /// Every emergency path (hot key, long-press, URL) comes here. Hides the panels even if the scheduler had no break.
    func emergencyExit() {
        send(.emergencyExit)
        runner.forceEmergencyHide()
    }

    /// Clean quit: stop ticking and store the snapshot with `cleanExit = true`.
    func shutDown() {
        timer?.cancel()
        hub.stopAll()
        save(cleanExit: true)
    }

    private func tick() {
        let fx = scheduler.tick(input(activity: hub.snapshot()))
        if Self.mono() - lastSave >= 30 { save(cleanExit: false) }
        run(fx)
    }

    private func run(_ fx: [Effect]) {
        if fx.contains(.persist) { save(cleanExit: false) }
        updateNapGuard()
        runner.run(fx)
    }

    /// App Nap drifts timers by minutes, so hold an activity whenever a break can come (spec §10).
    private func updateNapGuard() {
        let idle = switch scheduler.state {
        case .stopped, .paused, .outsideOfficeHours, .safeMode: true
        default: false
        }
        if !idle, napGuard == nil {
            napGuard = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Break timer")
        } else if idle, let g = napGuard {
            ProcessInfo.processInfo.endActivity(g)
            napGuard = nil
        }
    }

    private func input(activity: Activity = Activity()) -> TickInput {
        TickInput(mono: Self.mono(), wall: Date(), activity: activity)
    }

    private func save(cleanExit: Bool) {
        lastSave = Self.mono()
        let stored = StoredState(snapshot: scheduler.snapshot(wall: Date()), cleanExit: cleanExit, uncleanExits: uncleanExits)
        do { try stateStore.save(stored) } catch { Self.log.error("state save failed: \(error, privacy: .public)") }
    }
}
