import GazeCore
import SwiftUI

struct PlannedBreaksPage: View {
    @Bindable var model: SettingsModel

    static let presets: [(name: String, days: Set<Int>)] = [("Weekdays", [2, 3, 4, 5, 6]), ("Weekends", [1, 7]), ("Every day", Set(1...7))]

    /// What `validated()` would disable this break for: an earlier enabled break it overlaps.
    static func overlapName(at i: Int, in all: [PlannedBreak]) -> String? {
        all[..<i].first { $0.enabled && $0.overlaps(all[i]) }?.name
    }

    var body: some View {
        Form {
            ForEach($model.settings.plannedBreaks) { $b in
                Section {
                    PlannedBreakRows(planned: $b, overlap: model.settings.plannedBreaks.firstIndex { $0.id == b.id }
                        .flatMap { Self.overlapName(at: $0, in: model.settings.plannedBreaks) }) {
                        model.settings.plannedBreaks.removeAll { $0.id == b.id }
                    }
                }
            }
            Section {
                Button("Add planned break") { model.settings.plannedBreaks.append(PlannedBreak()) }
                Text("A planned break warns you ahead, then runs at its time. If you miss it, Gaze asks when you return.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct PlannedBreakRows: View {
    @Binding var planned: PlannedBreak
    let overlap: String?
    let onDelete: () -> Void
    private static let symbols = Calendar.autoupdatingCurrent.veryShortStandaloneWeekdaySymbols

    private var time: Binding<Date> {
        Binding {
            Calendar.autoupdatingCurrent.date(from: DateComponents(hour: planned.start.hour, minute: planned.start.minute)) ?? .now
        } set: {
            let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: $0)
            planned.start = DateComponents(hour: c.hour, minute: c.minute)
        }
    }

    var body: some View {
        Toggle(isOn: $planned.enabled) {
            HStack {
                Image(systemName: planned.symbol).frame(width: 24).accessibilityHidden(true)
                TextField("Name", text: $planned.name)
            }
        }
        .accessibilityLabel("Enabled")
        TextField("Symbol name", text: $planned.symbol)
        DatePicker("Starts", selection: time, displayedComponents: .hourAndMinute)
        Stepper(value: minutes($planned.duration), in: 1...120) { Text("Lasts \(Int(planned.duration / 60)) min") }
        if planned.crossesMidnight {
            Label("Ends after midnight", systemImage: "moon.stars").font(.caption).foregroundStyle(.secondary)
        }
        HStack(spacing: Tokens.space[0]) {
            ForEach(1...7, id: \.self) { d in
                Toggle(Self.symbols[d - 1], isOn: Binding(get: { planned.days.contains(d) }, set: {
                    if $0 { planned.days.insert(d) } else { planned.days.remove(d) }
                }))
                .toggleStyle(.button).frame(minWidth: 28, minHeight: 28).accessibilityLabel(Calendar.autoupdatingCurrent.weekdaySymbols[d - 1])
            }
        }
        HStack {
            ForEach(PlannedBreaksPage.presets, id: \.name) { p in Button(p.name) { planned.days = p.days } }
            Spacer()
            Button("Delete", role: .destructive, action: onDelete)
        }
        if let overlap {
            Label("Overlaps \(overlap)", systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.red)
        }
    }
}
