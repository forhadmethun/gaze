# Gaze

A smart break reminder for macOS. It waits for a good moment, warns you first, and holds breaks during calls, video, fullscreen apps and games.

Design: [docs/superpowers/specs/2026-12-12-gaze-design.md](docs/superpowers/specs/2026-12-12-gaze-design.md)

## Requirements

- macOS 15 or later
- Xcode 26 or later (with its command line tools)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

No Apple account is needed.

## Set up on a new Mac

```sh
git clone https://github.com/forhadmethun/gaze.git
cd gaze
scripts/setup-signing.sh   # once per Mac
make release               # builds and installs /Applications/Gaze.app
open /Applications/Gaze.app
```

`scripts/setup-signing.sh` creates a self-signed certificate named **Gaze Local Signing** in your login keychain. macOS asks once for your password to trust it for code signing. It then writes `Config/Signing.xcconfig`, which is git-ignored, so each Mac has its own.

Why sign at all: with a stable signature, launch at login keeps working across rebuilds. Ad-hoc signing also runs (copy `Config/Signing.xcconfig.example` to `Config/Signing.xcconfig` and skip the script), but you may need to re-enable launch at login after each rebuild.

The certificate is only trusted on the Mac that made it. A Gaze built here does not run on another Mac; clone and build there instead.

## Update

```sh
git pull
make release
```

`make release` quits nothing for you. Quit Gaze from its menu first, then open the new `/Applications/Gaze.app`. Settings and timer state are kept in `~/Library/Application Support/dev.gaze.Gaze/`.

## Development

| Command | What it does |
|---|---|
| `make test` | Runs the package tests (`Packages/GazeKit`) |
| `make run` | Builds and opens the Debug app, **Gaze Dev** |
| `make dmg` | Builds Release and writes `build/Gaze-3.0.0.dmg` |
| `make run-lockscreen` | Spike: Debug build with the private lock-screen widget |
| `make gen` | Regenerates `Gaze.xcodeproj` from `project.yml` |

The Debug app is separate from the installed one: bundle id `dev.gaze.Gaze.debug`, data in `~/Library/Application Support/dev.gaze.Gaze.debug/`, URL scheme `gaze-dev://`. It has a Debug menu with short timers.

## Features added in v2

- **Reminders:** blink and posture nudges plus up to 5 custom ones, each with its own interval, size, sound and "stay until ticked". They tick only while you are present and wait during breaks and calls. Off by default.
- **Planned breaks:** fixed-time breaks (lunch, a walk) on chosen weekdays. A regular break due just before one waits for it. If the start passes while you are on a call or away, Gaze shows one prompt: Start now, Snooze 5, or Skip today. Planned breaks are always skippable and never count against adherence.
- **Stats and Screen Score:** local-only daily stats: screen time, apps, breaks taken and skipped, sessions, and a Screen Score (hidden until 30 min of work today). Data lives under the support folder in `stats/`.
- **Website stats:** optional, per browser (Safari, Chrome, Arc, Brave and similar; not Firefox). Stores domains only, never URLs, paths or titles.
- **Hooks:** run a shell command, AppleScript or Shortcut on break start, end, skip or snooze. Event data arrives as `GAZE_EVENT`, `GAZE_BREAK_KIND`, `GAZE_BREAK_SECONDS` and `GAZE_OUTCOME` env vars. Each run is killed after 30 s; at most 4 run at once.
- **Shortcuts and Focus Filter:** 8 App Intents (Take a Break, Snooze, Skip Next, Pause, Resume, Start, Stop, Get Status). The Focus Filter can pause or stop Gaze while a Focus is on.
- **Global hot keys:** Start break, Snooze, Pause/resume, Start/stop. None are set by default; a chord needs ⌘ or ⌃. The emergency chord is never overridden.
- **Command line:** Settings, Automation, "Install command-line tool" writes `gaze` (Debug: `gaze-dev`) to `~/.local/bin`, or to `/opt/homebrew/bin` if you pick it. If your shell can't find it, add `export PATH="$HOME/.local/bin:$PATH"` to `~/.zshrc`. Commands: `gaze status`, `break [seconds]`, `pause [minutes]`, `resume`, `presenting on|off`, `settings`, `emergency`.
- **Smart Pause, calendar:** a timed event with guests or a video-call link holds breaks. "Hide event titles" shows just "Calendar". Off by default.
- **Smart Pause, screen sharing:** best-effort. Holds breaks while a listed recorder (OBS, Loom, CleanShot X, QuickTime) keeps the display awake, or the macOS screenshot tool runs. Off by default; it can misfire after a screenshot or while QuickTime plays a movie.

### Permissions

Gaze asks only when you turn the feature on. A denied permission shows a "Needs permission" row with an Open Settings button.

| Feature | Permission |
|---|---|
| Website stats | Automation (control the chosen browser) |
| Calendar Smart Pause | Calendars (full access) |
| Hooks using AppleScript or Shortcuts | Whatever the script or Shortcut itself touches |
| Hot keys, CLI, reminders, stats, screen-share heuristic | None |

## Features added in v3

- **Glass orb reminders with a ripple:** reminders fold into glass orbs (macOS 26; a material fallback on 15) and ripple when they appear or expand. Reduce Motion gives a soft pulse. A pure SwiftUI effect, no Metal.
- **Split-the-screen break:** the screen splits open over a still of your desktop to reveal a texture. Needs Screen Recording, requested only from an explicit Settings button; without it you get the texture alone.
- **Textures:** linen, cutting mat, five leathers and brushed metal, generated in code and usable as backgrounds.
- **Lock Mac on break:** off, long breaks only, or all, for scheduled and manual breaks. Uses a private macOS function, so it may need your password afterwards.
- **"Break finished while you were away":** a toast after unlock when a break completed while the screen was locked.
- **Toast screen:** pin toasts and reminders to one display.
- **Sound pack:** five synthesised sounds (chime, bloom, pebble, bell, gong).
- **App icon and `.dmg`:** `make dmg` builds Release and writes `build/Gaze-3.0.0.dmg` (self-signed, not notarized).
- **Lock-screen countdown (spike, off by default):** `make run-lockscreen` builds a Debug app with a private SkyLight countdown pill on the lock screen. Owner-run only; enable with `"lockScreenWidget": true` in `settings.json`. See `docs/superpowers/spikes/2026-12-14-v3-lockscreen-widget.md`.

## URL commands

`gaze://break` · `gaze://break?seconds=120` · `gaze://pause?minutes=30` · `gaze://resume` · `gaze://status` · `gaze://presenting?on=1` · `gaze://settings` · `gaze://emergency`

## If a break gets stuck

Any of these ends it at once:

- Hold **⌃⌥⌘⎋** (Control-Option-Command-Escape) for 3 seconds.
- Press and hold the small target in the break screen's top-left corner for 5 seconds.
- Run `open gaze://emergency` in Terminal.

## Remove

1. Quit Gaze and delete `/Applications/Gaze.app`.
2. Optional: delete `~/Library/Application Support/dev.gaze.Gaze/`.
3. Optional: in Keychain Access, delete the **Gaze Local Signing** certificate from the login keychain.
