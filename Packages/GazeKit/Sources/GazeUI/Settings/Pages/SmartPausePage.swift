import AppKit
import GazeCore
import SwiftUI

struct SmartPausePage: View {
    @Bindable var model: SettingsModel
    @State private var cameras: [(uid: String, name: String)] = []
    @State private var calendarDenied = false

    var body: some View {
        Form {
            Section("Detectors") {
                Toggle("Meetings (microphone or camera in use)", isOn: $model.settings.smartPause.meeting)
                Toggle("Video playback", isOn: $model.settings.smartPause.video)
                Toggle("Only when the video app is in front", isOn: $model.settings.smartPause.videoFrontmostOnly)
                    .disabled(!model.settings.smartPause.video).padding(.leading, Tokens.space[3])
                Toggle("Fullscreen apps and games", isOn: $model.settings.smartPause.fullscreen)
                Toggle("Deep-focus apps", isOn: $model.settings.smartPause.deepFocus)
            }
            Section("Calendar events") {
                Toggle("Calendar events", isOn: $model.settings.smartPause.calendar)
                Toggle("Hide event titles", isOn: $model.settings.smartPause.hideCalendarTitles)
                    .disabled(!model.settings.smartPause.calendar).padding(.leading, Tokens.space[3])
                if model.settings.smartPause.calendar && calendarDenied {
                    HStack {
                        Label("Needs calendar access", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Spacer()
                        Button("Open Settings", action: model.actions.openCalendarSettings)
                    }
                }
                Text("Delays breaks during a timed event that has guests or a call link. Event details stay on your Mac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Screen recording apps (best effort)") {
                Toggle("Screen recording apps (best effort)", isOn: $model.settings.smartPause.sharing)
                Text("Delays breaks while a listed app holds a display assertion or the macOS screenshot tool is running. The screenshot tool can keep running after a screenshot, and QuickTime holds a display assertion while playing a movie.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            StringListEditor(title: "Screen recording apps to watch", items: $model.settings.smartPause.sharingApps,
                             chooseApps: model.actions.chooseApps)
            Section("Timing") {
                Stepper("Idle after \(durationText(model.settings.idleThreshold))",
                        value: minutes($model.settings.idleThreshold), in: 1...60)
                Stepper("Cooldown after a pause ends: \(durationText(model.settings.cooldown))",
                        value: $model.settings.cooldown, in: 0...600, step: 30)
                Picker("Video, fullscreen and focus delay a break at most", selection: $model.settings.maxSoftDeferral) {
                    Text("Never stop waiting").tag(TimeInterval?.none)
                    Text("15 min").tag(TimeInterval?.some(900))
                    Text("30 min").tag(TimeInterval?.some(1800))
                    Text("60 min").tag(TimeInterval?.some(3600))
                }
            }
            StringListEditor(title: "Microphone: ignore these apps", items: $model.settings.smartPause.micIgnoreBundleIDs,
                             chooseApps: model.actions.chooseApps)
            Section("Camera: ignore these devices") {
                ForEach(cameraRows, id: \.uid) { cam in
                    Toggle(cam.name, isOn: Binding(
                        get: { model.settings.smartPause.cameraIgnoreDeviceIDs.contains(cam.uid) },
                        set: { on in
                            model.settings.smartPause.cameraIgnoreDeviceIDs.removeAll { $0 == cam.uid }
                            if on { model.settings.smartPause.cameraIgnoreDeviceIDs.append(cam.uid) }
                        }))
                    .accessibilityLabel("Ignore \(cam.name)")
                }
                if cameraRows.isEmpty { Text("No cameras found.").foregroundStyle(.secondary) }
            }
            StringListEditor(title: "Keep-awake tools to ignore", items: $model.settings.smartPause.videoHolderIgnore,
                             placeholder: "Process name or bundle id", chooseApps: model.actions.chooseApps)
            Section("Deep-focus apps") {
                ForEach($model.settings.smartPause.deepFocusApps, id: \.bundleID) { $app in
                    HStack {
                        Picker(app.bundleID, selection: $app.mode) {
                            Text("While open").tag(DeepFocusApp.Mode.open)
                            Text("While in front").tag(DeepFocusApp.Mode.foreground)
                            Text("While in front and fullscreen").tag(DeepFocusApp.Mode.foregroundFullscreen)
                        }
                        Button { model.settings.smartPause.deepFocusApps.removeAll { $0.bundleID == app.bundleID } } label: {
                            Image(systemName: "minus.circle").frame(minWidth: 28, minHeight: 28).contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless).accessibilityLabel("Remove \(app.bundleID)")
                    }
                }
                Button("Add app…") {
                    let have = Set(model.settings.smartPause.deepFocusApps.map(\.bundleID))
                    for id in model.actions.chooseApps() where !have.contains(id) {
                        model.settings.smartPause.deepFocusApps.append(DeepFocusApp(bundleID: id, mode: .foreground))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { cameras = model.actions.cameras() }
        // The macOS prompt can take any time to answer, so poll the live status while the toggle is on.
        .task(id: model.settings.smartPause.calendar) {
            while model.settings.smartPause.calendar, !Task.isCancelled {
                calendarDenied = model.actions.calendarPermissionNeeded()
                try? await Task.sleep(for: .seconds(1))
            }
            calendarDenied = false
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            calendarDenied = model.actions.calendarPermissionNeeded()
        }
    }

    /// Connected cameras, plus ignored ones that are unplugged (so they can still be un-ignored).
    private var cameraRows: [(uid: String, name: String)] {
        let missing = model.settings.smartPause.cameraIgnoreDeviceIDs.filter { id in !cameras.contains { $0.uid == id } }
        return cameras + missing.map { ($0, "\($0) (not connected)") }
    }
}
