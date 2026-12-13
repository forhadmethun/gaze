import AppKit
import GazeCore
import GazeSignals
import GazeUI
import os

/// The 1 Hz loop: signals, then scheduler, then effects. Owns persistence of the scheduler state.
@MainActor final class Engine {
    private(set) var scheduler: Scheduler
    private(set) var settings: GazeSettings
    let settingsStore: SettingsStore
    /// Called after every `update(settings:)`, so an open Settings window can follow changes made elsewhere.
    var onSettingsChanged: (() -> Void)?
    /// Second listener (the settings window owns `onSettingsChanged`): hot keys re-register here.
    var onSettingsApplied: (() -> Void)?
    private let stateStore: StateStore
    private let hub: SignalHub
    private let runner: EffectRunner
    private static let log = Logger(category: "engine")
    private static let reminderLog = Logger(category: "reminders")
    private var reminderClock: ReminderClock
    private var lastReminderMono = Engine.mono()
    let recorder: StatsRecorder
    private let appUsage = AppUsageTracker()
    let websites = WebsiteTracker()
    private var lastStatsMono = Engine.mono()
    private let hooks = HookRunner()
    /// The scheduler state before the batch `run` is handling: every scheduler change flows through `run`, so the last run's end is this run's start.
    private var stateBeforeRun: SchedulerState
    private var timer: DispatchSourceTimer?
    /// "Finished while you were away": fed by lock events and `.endBreak` effects (separate from the scheduler's away rules).
    private var lockNote = LockNote()
    #if LOCKSCREEN_WIDGET
    private let lockWidget = LockScreenWidget()
    #endif
    private var uncleanExits: [Date]
    private var lastSave: TimeInterval = 0
    private var napGuard: NSObjectProtocol?
    let presenting: PresentingSignal
    let calendar: CalendarSignal
    /// The latest snapshot's activity, for the sound mute rule.
    private(set) var lastActivity = Activity()
    private let sounds = SoundPlayer()
    /// Spec §10: the window list and IOPM assertions are polled only while this holds. Set each tick before the snapshot.
    private(set) var shouldPollExpensive = false

    #if DEBUG
    /// Debug menu: work 30 s, break 10 s, toast 10 s ahead, kept in memory only. Never compiled into Release.
    var shortTimers = false { didSet { applySettings() } }

    /// The interval the ring is measured against.
    var workInterval: TimeInterval { shortTimers ? 30 : settings.workInterval }
    /// What the toast ring is measured against.
    var warnLead: TimeInterval { shortTimers ? 10 : settings.warnLead }
    #else
    var workInterval: TimeInterval { settings.workInterval }
    var warnLead: TimeInterval { settings.warnLead }
    #endif

    static let focusFilterModeKey = "focusFilterMode"
    /// Gaze was stopped by a Focus Filter, so ending the Focus starts it again. Kept in UserDefaults across relaunches.
    var stoppedByFocus: Bool {
        get { UserDefaults.standard.bool(forKey: "stoppedByFocus") }
        set { UserDefaults.standard.set(newValue, forKey: "stoppedByFocus") }
    }

    /// The "Get status" intent's answer.
    func statusText() -> String {
        StatusLine.text(state: scheduler.state, secondsUntilDue: scheduler.secondsUntilDue, nextKind: scheduler.nextBreakKind, score: recorder.todayScore)
    }

    /// Monotonic seconds from a fixed reference. ContinuousClock keeps counting through sleep, which away accounting needs.
    nonisolated static func mono() -> TimeInterval { MonoClock.now() }

    init(settings settingsStore: SettingsStore, state stateStore: StateStore, hub: SignalHub, presenting: PresentingSignal, calendar: CalendarSignal, runner: EffectRunner) {
        let settings = settingsStore.load()
        let now = TickInput(mono: Self.mono(), wall: Date())
        let stored = stateStore.load()
        let (decision, exits) = decideLaunch(stored: stored, now: now.wall, shortBreak: settings.shortBreak)
        let recorder = StatsRecorder(store: StatsStore(directory: Paths.support.appending(path: "stats", directoryHint: .isDirectory), calendar: .autoupdatingCurrent),
                                     settings: settings.stats)
        self.recorder = recorder
        if case .abandonBreak(let snap, let outcome) = decision, let info = snap.breakInfo { // recorded by the launch effects
            Self.log.info("launch abandoned a \(info.kind.rawValue, privacy: .public) break: \(String(describing: outcome), privacy: .public)")
        }
        Self.log.info("launch decision \(String(describing: decision), privacy: .public)")
        self.settings = settings
        reminderClock = ReminderClock(settings: settings.reminders)
        self.settingsStore = settingsStore
        self.stateStore = stateStore
        self.hub = hub
        self.presenting = presenting
        self.calendar = calendar
        self.runner = runner
        uncleanExits = exits
        scheduler = Scheduler(settings: settings, calendar: .autoupdatingCurrent, now: now, launch: decision,
                              plannedResolved: stored?.snapshot.plannedResolved ?? [:]) // follows time-zone changes (spec §6.12)
        stateBeforeRun = scheduler.state
        save(cleanExit: false)
    }

    func start() {
        prewarmTexture()
        // Once: a later read would record them again. No hooks: these describe a break or away from before the launch.
        run(scheduler.consumeLaunchEffects(), hooks: false)
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tick() } }
        t.resume()
        timer = t
        updateNapGuard()
    }

    /// Settings window: save, then hand the scheduler the new values (the Debug short-timers override stays on top).
    func update(settings new: GazeSettings) {
        settings = new
        do { try settingsStore.save(new) } catch { Self.log.error("settings save failed: \(error, privacy: .public)") }
        reminderClock.apply(new.reminders)
        recorder.settings = new.stats
        applySettings()
        onSettingsChanged?()
        onSettingsApplied?()
    }

    /// Renders the chosen texture off the main thread ahead of the first break or Settings visit.
    private func prewarmTexture() {
        let kind: TextureKind
        switch settings.appearance.background {
        case .texture(let k), .split(let k): kind = k
        default: return
        }
        for scale in Set(NSScreen.screens.map(\.backingScaleFactor)) { TextureRenderer.prewarm(kind, scale: scale) }
    }

    private func applySettings() {
        prewarmTexture()
        #if DEBUG
        var s = settings
        if shortTimers { s.workInterval = 30; s.shortBreak = 10; s.warnLead = 10 }
        run(scheduler.apply(settings: s, at: input(), unclamped: shortTimers))
        #else
        run(scheduler.apply(settings: settings, at: input()))
        #endif
    }

    /// Anything but the Focus Filter's own commands (`fromFocus`) that starts or stops Gaze ends the Focus's claim on it.
    func send(_ command: Command, fromFocus: Bool = false) {
        if !fromFocus {
            switch command {
            case .start, .resume, .stop: stoppedByFocus = false
            default: break
            }
        }
        run(scheduler.handle(command, at: input()))
    }

    /// Focus Filter `perform()` and launch both come here: stores the mode, then applies Decision 9.
    func applyFocus(_ mode: FocusDecision.Mode) {
        UserDefaults.standard.set(mode.rawValue, forKey: Self.focusFilterModeKey)
        let d = FocusDecision.make(mode: mode, stoppedByFocus: stoppedByFocus, isStopped: scheduler.state == .stopped)
        FocusFilterSignal.shared.pauses = d.pauses
        stoppedByFocus = d.stoppedByFocus
        switch d.command {
        case .stop: send(.stop, fromFocus: true)
        case .start: send(.start, fromFocus: true)
        case nil: break
        }
    }

    /// Every emergency path (hot key, long-press, URL) comes here. Hides the panels even if the scheduler had no break.
    func emergencyExit() {
        send(.emergencyExit)
        runner.forceEmergencyHide()
    }

    /// Clean quit: stop ticking and store the snapshot with `cleanExit = true`.
    func shutDown() {
        timer?.cancel()
        #if LOCKSCREEN_WIDGET
        lockWidget.hide()
        #endif
        hub.stopAll()
        recorder.flush()
        save(cleanExit: true)
    }

    private func tick() {
        shouldPollExpensive = computeShouldPoll()
        let activity = hub.snapshot()
        lastActivity = activity
        for e in activity.events where e.kind == .lock { lockNote.screenLocked() }
        let fx = scheduler.tick(input(activity: activity))
        if Self.mono() - lastSave >= snapshotInterval { save(cleanExit: false) }
        run(fx)
        // The last lock/unlock event wins: an unlock then lock in one tick leaves the Mac locked.
        if activity.events.last(where: { $0.kind == .lock || $0.kind == .unlock })?.kind == .unlock { screenUnlocked() }
        updateLockWidget()
        tickStats()
        tickReminders(activity) // after the effects: a break that just ended has already hidden its panel
    }

    private func screenUnlocked() {
        if let text = lockNote.screenUnlocked() { runner.showNote(text, for: 6) }
    }

    /// Spike: the pill shows only during a break, and "Break finished" if it ended while locked.
    private func updateLockWidget() {
        #if LOCKSCREEN_WIDGET
        var text: String?
        if lockNote.isLocked, settings.lockScreenWidget {
            if case .onBreak(let info) = scheduler.state { text = String(format: "Break %d:%02d", Int(info.remaining) / 60, Int(info.remaining) % 60) }
            else if lockNote.finishedWhileLocked { text = "Break finished" }
        }
        lockWidget.update(text: text, placement: settings.lockScreenWidgetPlacement)
        #endif
    }

    private func tickStats() {
        let now = Self.mono(), delta = reminderDelta(gap: now - lastStatsMono)
        lastStatsMono = now
        recorder.ongoing = scheduler.ongoingSession
        let site: (browser: String, domain: String)?
        if !settings.stats.enabled { websites.reset(); site = nil }
        else if scheduler.isAway { site = nil } // no browser polling while away
        else { site = websites.tick(frontmost: appUsage.frontmost, enabled: settings.stats.websiteBrowsers, mono: now) }
        recorder.tick(delta: delta, state: scheduler.state, away: scheduler.isAway, frontmostApp: appUsage.frontmost, site: site, wall: Date())
    }

    /// Reminders count after the scheduler, so they see this tick's state. A planned wait is not a call (Decision 1).
    private func tickReminders(_ activity: Activity) {
        let now = Self.mono(), delta = reminderDelta(gap: now - lastReminderMono)
        lastReminderMono = now
        let hard = activity.hardReasons.contains { $0.isHard && !$0.isPlanned }
        let context = ReminderContext.from(state: scheduler.state, away: scheduler.isAway, hardReason: hard)
        guard let appearance = reminderClock.tick(delta: delta, context: context) else { return }
        showReminder(appearance, settings: settings.reminders, respectMute: true)
    }

    private func showReminder(_ appearance: ReminderAppearance, settings: ReminderSettings, respectMute: Bool) {
        Self.reminderLog.info("reminder ids \(appearance.ids.map(\.uuidString).joined(separator: ","), privacy: .public)")
        // The sound plays only when the card shows, and the mute rule is read then.
        runner.reminders.pin = self.settings.toastScreen
        runner.reminders.show(appearance, settings: settings) { [weak self] in
            guard let self, let sound = appearance.sound, !(respectMute && soundsMuted) else { return }
            sounds.preview(sound, volume: self.settings.sounds.volume)
        }
    }

    /// Settings "Preview": shows the reminder for real, sound included even when muted (like the sound ▶︎).
    func previewReminder(_ r: Reminder) {
        var rs = ReminderSettings()
        rs.custom = [r]
        showReminder(ReminderAppearance(ids: [r.id], sound: r.sound == .none ? nil : r.sound), settings: rs, respectMute: false)
    }

    var soundsMuted: Bool { SoundPolicy.isMuted(state: scheduler.state, activity: lastActivity, presenting: presenting.isOn) }

    /// Settings "Test": runs the hook now with a sample event, whatever its trigger or enabled flag.
    func testHook(_ hook: Hook) {
        hooks.run(hook, event: HookEvent(trigger: .breakStart, kind: .short, seconds: 20, outcome: nil))
    }

    func previewSound(_ choice: SoundChoice, volume: Double) { sounds.preview(choice, volume: volume) }

    private func run(_ fx: [Effect], hooks fireHooks: Bool = true) {
        for case .record(let e) in fx { recorder.record(e) }
        if fireHooks { hooks.fire(hookEvents(for: fx, state: stateBeforeRun), hooks: settings.automation.hooks) }
        stateBeforeRun = scheduler.state
        for case .playSound(let e) in fx { sounds.play(e, settings: settings.sounds, muted: soundsMuted) }
        if fx.contains(where: { if case .endBreak = $0 { true } else { false } }) { reminderClock.breakEnded() }
        for case .endBreak(let outcome) in fx {
            lockNote.breakEnded(outcome)
        }
        if fx.contains(.persist) { save(cleanExit: false) }
        updateNapGuard()
        runner.run(fx)
    }

    private func computeShouldPoll() -> Bool {
        switch scheduler.state {
        case .deferred: return true
        case .working, .warning, .countdown, .holdingOff: if scheduler.secondsUntilDue <= max(120, warnLead) { return true }
        default: return false // stopped, paused, outside hours, safe mode, on a break: nothing to defer
        }
        return IdleSignal.seconds() >= settings.idleThreshold - 10 || frontmostNeedsFullscreen
    }

    /// A deep-focus app in "foreground + fullscreen" mode is frontmost (spec §10 (d)).
    var frontmostNeedsFullscreen: Bool {
        guard settings.smartPause.deepFocus, let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return false }
        return settings.smartPause.deepFocusApps.contains { $0.bundleID == id && $0.mode == .foregroundFullscreen }
    }

    /// App Nap drifts timers by minutes, so hold an activity whenever a break can come (spec §10).
    private func updateNapGuard() {
        var idle = switch scheduler.state {
        case .stopped, .paused, .outsideOfficeHours, .safeMode: true
        default: false
        }
        // Spec §10: a planned break under 5 min away keeps the activity in any state (it also runs outside office hours).
        if idle, let next = scheduler.nextPlanned, next.start.timeIntervalSinceNow < 300 { idle = false }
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
