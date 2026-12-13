import GazeCore
import SwiftUI

public struct QuickLookActions {
    public var send: (Command) -> Void
    public var openSettings: () -> Void
    public var quit: () -> Void
    public init(send: @escaping (Command) -> Void, openSettings: @escaping () -> Void, quit: @escaping () -> Void) {
        self.send = send; self.openSettings = openSettings; self.quit = quit
    }
}

/// Today's chips: screen time, breaks taken (taken + natural + planned taken) and the Screen Score (nil while unknown).
public struct QuickLookChips: Equatable {
    public var screenTime: TimeInterval = 0
    public var breaks = 0
    public var score: Int?
    public init(screenTime: TimeInterval = 0, breaks: Int = 0, score: Int? = nil) { self.screenTime = screenTime; self.breaks = breaks; self.score = score }

    /// "4h12" from an hour on, else "45m".
    public static func duration(_ s: TimeInterval) -> String {
        let m = Int(s / 60)
        return m >= 60 ? "\(m / 60)h\(String(format: "%02d", m % 60))" : "\(m)m"
    }
}

struct QuickLookChipsView: View {
    var chips: QuickLookChips

    private func chip(_ symbol: String, _ text: String, label: String, _ color: Color = .primary) -> some View {
        HStack(spacing: Tokens.space[0]) {
            Text(symbol)
            Text(text).font(Tokens.number(size: 13)).foregroundStyle(color)
        }
        .padding(.horizontal, Tokens.space[1]).padding(.vertical, Tokens.space[0])
        .background(.quaternary, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private static func spoken(_ s: TimeInterval) -> String {
        let m = Int(s / 60), h = m / 60
        return h > 0 ? "\(h) \(h == 1 ? "hour" : "hours") \(m % 60) minutes" : "\(m) \(m == 1 ? "minute" : "minutes")"
    }

    private static func color(_ band: ScoreBand) -> Color {
        switch band { case .green: .green; case .amber: .orange; case .red: .red }
    }

    var body: some View {
        HStack(spacing: Tokens.space[1]) {
            chip("⏱", QuickLookChips.duration(chips.screenTime), label: "Screen time \(Self.spoken(chips.screenTime))")
            chip("☕", "\(chips.breaks)", label: "\(chips.breaks) \(chips.breaks == 1 ? "break" : "breaks") taken")
            if let score = chips.score {
                chip("★", "\(score)", label: "Screen Score \(score)", Self.color(scoreBand(score)))
            }
        }
    }
}

public struct QuickLookModel {
    public var chips: QuickLookChips
    public var ringProgress: Double
    public var title: String
    public var subtitle: String
    public var snoozeOptions: [TimeInterval]
    public var lastAway: AwayRecord?
    public var nextPlanned: String?
    public var safeMode: Bool
    public var actions: QuickLookActions

    public init(scheduler s: Scheduler, interval: TimeInterval, snoozeOptions: [TimeInterval], chips: QuickLookChips = QuickLookChips(), now: Date = .now, actions: QuickLookActions) {
        let kind = s.nextBreakKind
        ringProgress = MenuBarFormatter.progress(secondsUntilDue: s.secondsUntilDue, interval: interval)
        title = MenuBarFormatter.title(state: s.state, secondsUntilDue: s.secondsUntilDue, secondsSinceBreak: s.activeWorkSeconds,
                                       nextKind: .short, mode: .untilBreak, style: .text, now: now) ?? "–"
        subtitle = switch s.state {
        case .working, .warning, .countdown: "Next: \(kind == .long ? "long" : "short") break"
        case .holdingOff: "Break when you pause typing"
        case .onBreak: "On a break"
        case .deferred: "Break deferred"
        case .paused: "Paused"
        case .stopped: "Stopped"
        case .outsideOfficeHours: "Outside office hours"
        case .safeMode: "Safe mode"
        }
        self.snoozeOptions = snoozeOptions
        self.chips = chips
        lastAway = s.lastAway
        nextPlanned = s.nextPlanned.flatMap { Calendar.autoupdatingCurrent.isDate($0.start, inSameDayAs: now) ? "Next planned: \($0.name) \($0.start.formatted(date: .omitted, time: .shortened))" : nil }
        safeMode = s.state == .safeMode
        self.actions = actions
    }
}

/// The left-click popover (spec §9 Quick Look panel).
public struct QuickLookView: View {
    var model: QuickLookModel
    @State private var customMinutes = 5
    @State private var showCustom = false

    public init(model: QuickLookModel) { self.model = model }

    private var send: (Command) -> Void { model.actions.send }

    public var body: some View {
        VStack(spacing: Tokens.space[3]) {
            if model.safeMode {
                VStack(spacing: Tokens.space[1]) {
                    Text("Gaze recovered from a crash. Resume?").multilineTextAlignment(.center)
                    Button("Resume") { send(.resume) }.keyboardShortcut(.defaultAction)
                }
                .padding(Tokens.space[3])
                .frame(maxWidth: .infinity)
                .glassSurface(radius: Tokens.controlRadius)
            }
            ProgressRing(progress: model.ringProgress, label: model.title)
            Text(model.subtitle).font(.subheadline).foregroundStyle(.secondary)
            QuickLookChipsView(chips: model.chips)
            if let planned = model.nextPlanned { Text(planned).font(.subheadline).foregroundStyle(.secondary) }

            Grid(horizontalSpacing: Tokens.space[1], verticalSpacing: Tokens.space[1]) {
                GridRow {
                    Button("Start break") { send(.startBreakNow) }
                    Button("Custom…") { withAnimation(Tokens.spring) { showCustom.toggle() } }
                }
                GridRow {
                    Menu("Snooze") {
                        ForEach(model.snoozeOptions, id: \.self) { s in Button("\(Int(s / 60)) min") { send(.snooze(s)) } }
                    }
                    Menu("Pause") {
                        Button("15 minutes") { send(.pause(.minutes(15))) }
                        Button("1 hour") { send(.pause(.minutes(60))) }
                        Button("Until tomorrow") { send(.pause(.untilTomorrow)) }
                        Button("Indefinitely") { send(.pause(.indefinitely)) }
                        Divider()
                        Button("Resume") { send(.resume) }
                    }
                }
            }
            .controlSize(.large)
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: Tokens.controlRadius))

            if showCustom {
                HStack {
                    Stepper("\(customMinutes) min", value: $customMinutes, in: 1...60).font(Tokens.number(size: 13, weight: .regular))
                    Spacer()
                    Button("Start") { send(.customBreak(TimeInterval(customMinutes * 60), .ui)) }
                }
            }

            if let away = model.lastAway {
                Menu("Last away \(Int(away.duration / 60))m · \(away.credited == nil ? "not counted" : "counted")") {
                    Text(away.credited.map { "Counted as a \($0.rawValue) break" } ?? "Too short to count as a break")
                    if away.undoable { Button("That wasn't a break") { send(.undoLastAway) } }
                }
                .menuStyle(.borderlessButton)
            }

            HStack {
                Button("Settings…") { model.actions.openSettings() }
                Spacer()
                Button("Quit") { model.actions.quit() }
            }
            .buttonStyle(.borderless)
        }
        .padding(Tokens.space[4])
        .frame(width: 340)
    }
}
