<p align="center"><img src="docs/images/icon.png" alt="Gaze icon" width="128"></p>

# Gaze

Gaze is a break reminder that lives in the macOS menu bar. It counts your working time, warns you before a break, and then covers the screen for a short rest. It waits for a good moment: it holds breaks during calls, video, fullscreen apps and games, and it counts time away from the keyboard as a break. It makes no network connections unless you turn on online quotes, and all your data stays on your Mac.

Design: [docs/superpowers/specs/2026-12-12-gaze-design.md](docs/superpowers/specs/2026-12-12-gaze-design.md). Version history: [CHANGELOG.md](CHANGELOG.md).

## Screenshots

Rendered offscreen from the real views by `make screenshots`. Glass and blur may look flatter here than on a Mac.

| | |
|---|---|
| ![Break screen with an animated background](docs/images/break-animated.png) | ![Break screen with a leather texture](docs/images/break-texture.png) |
| Break screen with an animated background: ring, message, idea and buttons. | Break screen with a texture background. |
| ![Heads-up toast](docs/images/toast.png) | ![Note shown after a break finished while you were away](docs/images/toast-away.png) |
| Heads-up toast before a break, with Start now and Snooze. | The note shown after unlock when a break finished while you were away. |
| ![Quick Look panel](docs/images/quick-look.png) | ![Reminders as glass cards and a folded orb](docs/images/reminders.png) |
| Quick Look panel (left-click the menu bar item). | Reminders: cards, a small orb, and a folded orb above. |
| ![Stats screen](docs/images/stats.png) | ![Settings: presets and background gallery](docs/images/settings.png) |
| Stats: Screen Score, work and break time per day, apps. | Settings: break presets and the background gallery. |

## Features

### Breaks and schedule

- Work and break timers with five presets: Balanced (20 min work, 20 s break), Deep Focus, Eye Care, Wellness and Classic Stretch. You can also set your own values.
- Short breaks, plus optional long breaks every N breaks.
- Three difficulty levels: Casual (skip any time), Balanced (Skip turns on after 5 seconds) and Hardcore (no Skip, Snooze or End early on scheduled breaks).
- A heads-up toast before each break with Start now and Snooze (+1, +5, +15 min), then a countdown pill that follows the pointer.
- Snooze limits, office hours (Gaze is idle outside them), pause for 15 minutes, 1 hour, until tomorrow or indefinitely, and a menu bar item with a countdown, ring or icon.
- Time away from the Mac (lock, sleep, screensaver, idle, user switch) counts as a break when it is long enough. Quick Look can undo it.

### Break screen

- One full-screen panel per display, over fullscreen apps and every Space. It does not take focus from your app.
- Backgrounds: 8 gradients, 3 animated ones (Aurora, Nebula, Drift), your desktop wallpaper, one of your images, or a folder of images. Dim and blur are adjustable.
- Textures: linen, cutting mat, five leathers and brushed metal, generated in code.
- Split the screen: the screen opens over a still of your desktop to reveal a texture. This needs Screen Recording; without it you get the texture alone.
- A message, a quote or a break idea (eye, neck and wrist exercises), from bundled lists or your own.

### Smart Pause

Gaze holds a break instead of interrupting these:

- Calls: microphone or camera in use.
- Video playing, fullscreen apps and games, and a list of deep-focus apps.
- "I'm presenting", set from the menu, a hot key, the URL scheme or the CLI.
- Calendar events with guests or a video-call link (optional).
- Screen sharing or recording (optional, best-effort).
- Focus modes, through the Focus Filter.

Calls and sharing hold a break until they end. Video, fullscreen and Focus hold it for a limited time. If you work past a break, a small amber pill nudges you every 10 minutes (never during a call or a share).

### Reminders

Blink and posture nudges plus up to 5 custom reminders. Each has its own interval, size (small, medium, large), SF Symbol, sound and "stay until ticked". Reminders show as glass cards (a material fallback on macOS 15) and fold into small orbs when others arrive. They tick only while you are present and wait during breaks and calls. Off by default.

### Planned breaks

Fixed-time breaks (lunch, a walk) on chosen weekdays. A regular break due just before one waits for it. If the start passes while you are on a call or away, Gaze shows one prompt: Start now, Snooze 5, or Skip today. Planned breaks are always skippable and never count against adherence.

### Stats and Screen Score

Daily screen time, breaks taken, skipped and natural, longest and median session, and app usage, shown for today or the week. The Screen Score (0 to 100, hidden until 30 minutes of work today) combines how well you keep to your breaks and how long your sessions run. Website stats are optional, per browser (Safari, Chrome, Arc, Brave and similar; not Firefox), and store domains only, never URLs, paths or titles.

### Automation

- **URL scheme:** `gaze://break`, `gaze://pause` and more. See [URL commands and CLI](#url-commands-and-cli).
- **Command line:** Settings, Automation, "Install command-line tool" writes `gaze` (Debug: `gaze-dev`) to `~/.local/bin`, or to `/opt/homebrew/bin` if you pick it.
- **Hooks:** run a shell command, AppleScript or Shortcut on break start, end, skip or snooze. Event data arrives as the environment variables `GAZE_EVENT`, `GAZE_BREAK_KIND`, `GAZE_BREAK_SECONDS` and `GAZE_OUTCOME`. Each run is killed after 30 s, and at most 4 run at once.
- **Shortcuts:** 8 App Intents (Take a Break, Snooze, Skip Next, Pause, Resume, Start, Stop, Get Status), also available to Siri and Spotlight.
- **Focus Filter:** pause or stop Gaze while a Focus is on.
- **Global hot keys:** Start break, Snooze, Pause/resume, Start/stop. None are set by default; a chord needs ⌘ or ⌃. The emergency chord is never overridden.

### Safety

- Three emergency exits that always work, even in Hardcore. See [Emergency exits](#emergency-exits).
- A hang watchdog: if the app stops responding while a break is showing, it aborts and the operating system removes the break screen at once. Every break panel also has a hard maximum lifetime (break length plus 60 s).
- Safe mode: after repeated crashes Gaze starts paused, shows "Gaze recovered from a crash. Resume?" in Quick Look and Settings, and waits for you.
- A break that was on screen when the app died is never shown again at the next launch.

### Polish

- Sounds: your macOS system sounds, your own file, or five built-in synthesised sounds (chime, bloom, pebble, bell, gong), with separate choices for the heads-up, break start and break end, and a volume slider.
- Pin toasts and reminders to one display.
- Lock Mac on break: off, long breaks only, or all scheduled and manual breaks. It uses a private macOS function, so you may need your password afterwards.
- Launch at login, an onboarding walk-through, export and import of settings as JSON, and an app icon.
- Lock-screen countdown (spike, off by default): see [Development](#development).

## Install

### From a .dmg

```sh
make dmg    # builds Release and writes build/Gaze-3.0.0.dmg
```

Open the `.dmg` and drag Gaze to Applications.

### With make release

```sh
make release    # builds Release and installs /Applications/Gaze.app
open /Applications/Gaze.app
```

### Without Xcode

```sh
make release-clt    # builds, installs and opens /Applications/Gaze.app
```

This needs only the Command Line Tools (`xcode-select --install`) with a macOS 26 SDK, not Xcode or XcodeGen. It quits a running Gaze first. Siri and Shortcuts actions are not available in this build, because registering them needs Xcode.

### First launch of a self-signed app

Gaze is signed with a self-signed certificate (see [Signing](#signing)) and is not notarized. The certificate is only trusted on the Mac that made it, so a Gaze built here may not open on another Mac. Clone and build there instead. If macOS blocks a copy that came from a `.dmg` or a download, Control-click the app, choose Open, and confirm. Gaze has no Dock icon: look for its eye icon in the menu bar. A short walk-through runs on first launch.

### Update

```sh
git pull
make release
```

`make release` quits nothing for you. Quit Gaze from its menu first, then open the new `/Applications/Gaze.app`. Settings and timer state are kept in `~/Library/Application Support/dev.gaze.Gaze/`.

## Permissions

All permissions are optional. Gaze asks only when you turn the feature on. A denied permission shows a "Needs permission" row with an Open Settings button.

| Feature | Permission |
|---|---|
| Split-the-screen break | Screen Recording, requested only from an explicit button in Settings, Appearance |
| Website stats | Automation (control the chosen browser) |
| Calendar Smart Pause | Calendars (full access) |
| Hooks using AppleScript or Shortcuts | Whatever the script or Shortcut itself touches |
| Launch at login | Approval in System Settings, Login Items, if macOS asks |
| Everything else (breaks, call, video and fullscreen detection, hot keys, CLI, reminders, stats, screen-share heuristic) | None |

## Privacy

Gaze makes no network connections by default. The one exception is Settings, Appearance, "Fetch new quotes online", which is off until you turn it on. Gaze then asks [ZenQuotes](https://zenquotes.io/) for new quotes once a day. It sends no data about you, but ZenQuotes can see your IP address, as any website can. Turning the switch off deletes the saved quotes.

Settings, timer state and stats are stored locally in `~/Library/Application Support/dev.gaze.Gaze/` (Debug build: `dev.gaze.Gaze.debug`). Website stats keep domains only. You can delete all stats from Settings, Stats, or delete that folder.

## Emergency exits

If a break gets stuck, any of these ends it at once:

- Hold **⌃⌥⌘⎋** (Control-Option-Command-Escape) for 3 seconds.
- Press and hold the small target in the break screen's top-left corner for 5 seconds.
- Run `open gaze://emergency` in Terminal.

## URL commands and CLI

URL commands (Debug build: `gaze-dev://`):

`gaze://break` · `gaze://break?seconds=120` · `gaze://pause?minutes=30` · `gaze://resume` · `gaze://status` · `gaze://presenting?on=1` · `gaze://settings` · `gaze://emergency`

URL commands only change state; they cannot change settings or run code. Breaks started from a URL are capped at 30 minutes and are always skippable.

The command-line tool is a thin script over the same commands: `gaze status`, `break [seconds]`, `pause [minutes]`, `resume`, `presenting on|off`, `settings`, `emergency`. If your shell can't find it, add `export PATH="$HOME/.local/bin:$PATH"` to `~/.zshrc`.

## Development

Requirements:

- macOS 15 or later
- Xcode 26 or later (with its command line tools)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

No Apple account is needed.

| Command | What it does |
|---|---|
| `make gen` | Regenerates `Gaze.xcodeproj` from `project.yml` |
| `make test` | Runs the package tests (`Packages/GazeKit`) |
| `make run` | Builds and opens the Debug app, **Gaze Dev** |
| `make release` | Builds Release and installs `/Applications/Gaze.app` |
| `make release-clt` | Same without Xcode: builds with the Command Line Tools, installs and opens the app |
| `make dmg` | Builds Release and writes `build/Gaze-3.0.0.dmg` |
| `make screenshots` | Renders `docs/images/*.png` offscreen with `ImageRenderer` (no screen capture, no app launch) |
| `make run-lockscreen` | Spike: Debug build with the private lock-screen widget |
| `make icon` | Regenerates the app icon from `scripts/make-icon.swift` |

The Debug app is separate from the installed one: bundle id `dev.gaze.Gaze.debug`, data in `~/Library/Application Support/dev.gaze.Gaze.debug/`, URL scheme `gaze-dev://`. It has a Debug menu (Option-click the menu bar item) with short timers.

### Set up on a new Mac

```sh
git clone https://github.com/forhadmethun/gaze.git
cd gaze
scripts/setup-signing.sh   # once per Mac
make release               # builds and installs /Applications/Gaze.app
open /Applications/Gaze.app
```

### Signing

`scripts/setup-signing.sh` creates a self-signed certificate named **Gaze Local Signing** in your login keychain. macOS asks once for your password to trust it for code signing. It then writes `Config/Signing.xcconfig`, which is git-ignored, so each Mac has its own.

Why sign at all: with a stable signature, launch at login keeps working across rebuilds. Ad-hoc signing also runs (copy `Config/Signing.xcconfig.example` to `Config/Signing.xcconfig` and skip the script), but you may need to re-enable launch at login after each rebuild.

### Screenshots

`make screenshots` runs `ScreenshotTests` in `GazeUITests` with `GAZE_SCREENSHOTS` set to `docs/images`. In a normal `make test` run these tests are skipped. The Settings pages use AppKit-backed forms that `ImageRenderer` cannot draw, so the settings image shows the preset cards and background gallery that the pages are built from.

### Project layout

```
App/                      The app target: AppDelegate, engine, panels, menu bar, automation, safety
  Resources/              Asset catalog (icon, accent colour) and gaze-cli.sh
Packages/GazeKit/
  Sources/GazeCore/       Settings, scheduler, stats, content: pure logic, no UI
  Sources/GazeSignals/    Idle, away, call, video, fullscreen and calendar detection
  Sources/GazeUI/         SwiftUI views: break, toast, Quick Look, reminders, stats, settings
  Tests/                  Swift Testing suites for all three
Config/                   Signing.xcconfig (git-ignored) and its example
scripts/                  setup-signing.sh, make-dmg.sh, make-icon.swift
Spikes/                   Throwaway experiments from v1
docs/                     Spec, plans, acceptance checklists, spikes, screenshots
project.yml               XcodeGen definition of the Xcode project
```

The Lock-screen countdown spike is described in `docs/superpowers/spikes/2026-12-14-v3-lockscreen-widget.md`. Owner-run only: enable it with `"lockScreenWidget": true` in `settings.json`, then `make run-lockscreen`.

## Docs

- Design spec: [docs/superpowers/specs/2026-12-12-gaze-design.md](docs/superpowers/specs/2026-12-12-gaze-design.md)
- Plans: [v1](docs/superpowers/plans/2026-12-12-gaze-v1.md), [v2](docs/superpowers/plans/2026-12-13-gaze-v2.md), [v3](docs/superpowers/plans/2026-12-14-gaze-v3.md)
- Acceptance checklists: [v1](docs/superpowers/checklists/v1-acceptance.md), [v2](docs/superpowers/checklists/v2-acceptance.md), [v3](docs/superpowers/checklists/v3-acceptance.md)
- Spikes: [v1](docs/superpowers/spikes/2026-12-12-v1-spikes.md), [Focus Filter](docs/superpowers/spikes/2026-12-13-v2-focus-filter.md), [lock-screen widget](docs/superpowers/spikes/2026-12-14-v3-lockscreen-widget.md)

## Uninstall

1. Quit Gaze and delete `/Applications/Gaze.app`.
2. Optional: delete `~/Library/Application Support/dev.gaze.Gaze/`.
3. Optional: in Keychain Access, delete the **Gaze Local Signing** certificate from the login keychain.
