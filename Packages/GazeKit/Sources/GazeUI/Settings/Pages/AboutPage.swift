import GazeCore
import SwiftUI

struct AboutPage: View {
    var model: SettingsModel
    @State private var confirmRestore = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "—"
        let b = info?["CFBundleVersion"] as? String ?? "—"
        return "Version \(v) (\(b))"
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Tokens.space[0]) {
                    Text("Gaze").font(.title2.weight(.semibold))
                    Text(version).foregroundStyle(.secondary)
                }
            }
            Section {
                Button("Show welcome again", action: model.actions.showWelcome)
            }
            Section("Settings file") {
                HStack {
                    Button("Export…", action: model.actions.exportSettings)
                    Button("Import…", action: model.actions.importSettings)
                    Spacer()
                    Button("Reveal settings file", action: model.actions.revealSettingsFile)
                }
                Button("Restore defaults…", role: .destructive) { confirmRestore = true }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Restore default settings?", isPresented: $confirmRestore) {
            Button("Restore defaults", role: .destructive, action: model.actions.restoreDefaults)
        } message: {
            Text("Every setting goes back to its default. This cannot be undone.")
        }
    }
}
