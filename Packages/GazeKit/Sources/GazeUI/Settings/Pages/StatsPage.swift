import GazeCore
import SwiftUI

/// The Stats screen on top, then its settings.
struct StatsPage: View {
    @Bindable var model: SettingsModel
    @State private var denied: Set<String> = []
    @State private var snapshot = StatsSnapshot()
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section { StatsView(days: snapshot.days, todayScore: snapshot.todayScore, ongoing: snapshot.ongoing, appNames: snapshot.appNames) }
            Section("Collect") {
                Toggle("Record stats", isOn: $model.settings.stats.enabled)
                Toggle("App usage", isOn: $model.settings.stats.appUsage)
                Stepper(value: $model.settings.stats.retentionDays, in: 30...3650, step: 10) {
                    Text("Keep stats for \(model.settings.stats.retentionDays) days")
                }
                .accessibilityValue("\(model.settings.stats.retentionDays) days")
                Button("Delete all stats…", role: .destructive) { confirmDelete = true }
                    .frame(minHeight: 28)
                    .confirmationDialog("Delete all stats?", isPresented: $confirmDelete) {
                        Button("Delete all stats", role: .destructive) {
                            model.actions.deleteAllStats()
                            snapshot = model.actions.statsSnapshot()
                        }
                    } message: { Text("This erases your history and can't be undone.") }
            }
            Section("Website stats") {
                ForEach(supportedBrowsers, id: \.id) { browser in
                    Toggle(browser.name, isOn: Binding(
                        get: { model.settings.stats.websiteBrowsers.contains(browser.id) },
                        set: { on in
                            if on { model.settings.stats.websiteBrowsers.insert(browser.id) } else { model.settings.stats.websiteBrowsers.remove(browser.id) }
                        }))
                    if denied.contains(browser.id) && model.settings.stats.websiteBrowsers.contains(browser.id) {
                        HStack {
                            Label("Needs permission", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Spacer()
                            Button("Open Settings", action: model.actions.openAutomationSettings)
                        }
                    }
                }
                Text("Gaze reads only the domain of the front tab, every 5 s, while that browser is in front. Never the full address, page titles or history. macOS asks once per browser. Firefox can't be read.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task(id: model.windowVisible) {
            while !Task.isCancelled && model.windowVisible {
                snapshot = model.actions.statsSnapshot()
                try? await Task.sleep(for: .seconds(10))
            }
        }
        .task {
            while !Task.isCancelled {
                denied = model.actions.websitePermissionNeeded()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}
