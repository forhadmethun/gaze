import GazeCore
import SwiftUI

/// Task 10 adds the rest of the page around the website section.
struct StatsPage: View {
    @Bindable var model: SettingsModel
    @State private var denied: Set<String> = []

    var body: some View {
        Form {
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
        .task {
            while !Task.isCancelled {
                denied = model.actions.websitePermissionNeeded()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}
