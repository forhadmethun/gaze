# Spike: App Intents and Focus Filter registration (2026-12-13)

## Built

- `App/Sources/Intents/IntentBridge.swift`: `@MainActor enum IntentBridge { static weak var engine }`, set in `applicationDidFinishLaunching`.
- `App/Sources/Intents/FocusFilter.swift`: `FocusMode` (`noChange`, `pause`, `stop`) and `GazeFocusFilter: SetFocusFilterIntent` (`perform()` only logs, category `intents`).
- `App/Sources/Intents/GazeIntents.swift`: `GetStatusIntent`, "Get Gaze Status", returns `String(describing: engine.scheduler.state)`.
- `project.yml` unchanged.

## Evidence (Debug "Gaze Dev", self-signed "Gaze Local Signing")

1. `xcodebuild ... Debug build`: `** BUILD SUCCEEDED **`.
2. `Gaze Dev.app/Contents/Resources/Metadata.appintents` exists, holds `extract.actionsdata` and `version.json`. The actions data contains `GazeFocusFilter` (system protocol `com.apple.link.systemProtocol.FocusConfiguration`, parameter `mode`, default `noChange`) and `GetStatusIntent`. So the AppIntents metadata step runs with no project setting.
3. `mdfind "kMDItemCFBundleIdentifier == dev.gaze.Gaze.debug"` returned:
   - `.../lookaway/build/DerivedData/Build/Products/Debug/Gaze Dev.app`
   - `~/Library/Developer/Xcode/DerivedData/Gaze-bvgepdzuemfnuvgujhdouzunmwud/Build/Products/Debug/Gaze Dev.app`
   So LaunchServices knows the build.
4. `shortcuts list | grep -i gaze`: no output (expected: that lists user shortcuts, not actions).
5. Finding: the stock Debug build (`make run`) does not launch here, with or without this change (verified on a stash of the branch). dyld: `Library not loaded: @rpath/Gaze Dev.debug.dylib ... mapping process and mapped file (non-platform) have different Team IDs`. Xcode's `ENABLE_DEBUG_DYLIB` splits Debug into a stub and a dylib, and the self-signed identity (no Team ID) fails library validation. With `ENABLE_DEBUG_DYLIB=NO` (command line, scratch derived data, project untouched) the app launched and ran. Signing was not touched.
6. Because the app never ran under the stock Debug build, whether the Shortcuts app and System Settings list the actions was not checked by an agent. It needs the owner on the Release build (Release has no debug dylib).

## Decision

Rest of v2 proceeds whatever the owner's result. If the Focus Filter is missing from System Settings, Task 12 ships it anyway, noted as unverified. Owner checks are in `docs/superpowers/checklists/v2-acceptance.md`.
