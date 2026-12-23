# Changelog

All notable changes to Gaze are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

The versions below are the releases described in `docs/superpowers/plans/`. The app's `Info.plist` reported `0.1.0` for the v1 and v2 builds; it reports `3.0.0` from v3.

## [Unreleased]

### Added

- Stats history: arrows above the chart page back one day or week at a time, as far as the oldest kept day with data. A Today button returns to the current period. Past days show their own Screen Score.
- Skip-ahead limit (Breaks › Skip ahead, off by default): at most N breaks a day may be skipped before they start. The menu shows how many are left.
- Combine reminders (Reminders, off by default): a reminder due within the next minute shows with the one due now.
- Three drawn animated backgrounds: Starfield, Embers and Waves. They ignore the blur setting, and show a still frame in the gallery and with Reduce Motion.
- Encouragement on the break screen (Appearance › Messages, on by default): one proverb, quote or tip under the break idea, from about 300 built-in lines. "Fetch new quotes online" (off by default) adds new quotes from ZenQuotes once a day. It is the only time Gaze uses the network, and turning it off deletes the saved quotes.
- `make release-clt` builds and installs Gaze with only the Command Line Tools, for Macs without Xcode. Siri and Shortcuts actions are not available in that build.

### Fixed

- Breaks no longer end a few seconds after they start when "Hey Siri" is on. Siri's listener opens the microphone whenever the speakers play a sound, and Gaze took its own break-start sound for a call.
- Smart Pause no longer stays stuck on "Meeting" or "Camera" after a call ends. The microphone and camera signals were purely event-driven, so a dropped "stopped" notification (across sleep, or when `coreaudiod` or the camera daemon restarts) froze the last "in use" state and the timer never resumed. Both signals now re-read the state every 5 seconds and re-register their listeners on wake.

## [3.0.0] - 2026-12-14

### Added

- Glass orb reminders with a ripple. Reminders fold into orbs and expand back, and ripple when they appear. macOS 26 uses glass; macOS 15 uses a material fallback. Reduce Motion gives a soft pulse.
- Split-the-screen break: the screen opens over a still of your desktop to reveal a texture. It needs Screen Recording, which is requested only from a Settings button. Without it the break shows the texture alone.
- Procedural textures (linen, cutting mat, five leathers, brushed metal), usable as break backgrounds in the gallery.
- Lock Mac on break: off, long breaks only, or all scheduled and manual breaks.
- "Break finished while you were away" toast after unlock.
- Toast screen: pin toasts and reminders to one display. An unplugged display falls back to the active screen.
- Sound pack: five synthesised sounds (chime, bloom, pebble, bell, gong).
- App icon, version 3.0.0 and `make dmg`, which writes `build/Gaze-3.0.0.dmg` (self-signed, not notarized).
- Lock-screen countdown spike, off by default, behind the `LOCKSCREEN_WIDGET` build flag (`make run-lockscreen`, owner-run only).
- `make screenshots` renders the README images offscreen with `ImageRenderer`. The README is rewritten and this changelog added.

### Changed

- The ripple is a pure SwiftUI effect, not a Metal shader, because the Metal toolchain was not installed.
- Texture cache is bounded (LRU of 3) and gallery thumbnails are rendered as small 128 pt tiles. Textures render off the main thread and are prewarmed.
- Break panels are torn down on a fixed 0.5 s deadline.
- The screen picker is tagged by display id.
- The Debug build disables Xcode's separate debug dylib so a self-signed Debug build launches.

### Fixed

- Release builds were missing the AppIcon, the AccentColor and `gaze-cli.sh`. The `resources:` key in `project.yml` is not an XcodeGen key and was ignored; `App/Resources` is now a source path. This also means the "Install command-line tool" button works in Release builds, which it did not in v2.
- Release builds no longer ship the `com.apple.security.get-task-allow` entitlement.
- Lock on break no longer fires for a break that starts when a hold-off expires.
- The lock note clears when the session becomes active again, and checks the space id and lock state.
- Ripple rings animate, the pop scales the glass, and Reduce Motion cross-fades.
- Reminder preview passes the ripple setting.

### Known issues

- Opening the Settings background gallery can evict the prewarmed break texture, so the next break may show a flat colour for about 1 second.
- Two timing tests (texture render speed and the hung split-screen capture timeout) are flaky under load.
- The lock-screen countdown is an unverified spike: the private SkyLight signatures have not been checked and the kill criteria have not been run.
- The ripple and the textures use no Metal shaders.
- Lock on break uses a private macOS function and may need your password afterwards.
- Release builds are self-signed and not notarized.

## [2.0.0] - 2026-12-13

The app bundle still reported version `0.1.0`.

### Added

- Wellness reminders: blink and posture nudges plus up to 5 custom ones, each with its own interval, size, symbol, sound and "stay until ticked". They are held across breaks and calls and combine when due together.
- Planned breaks: fixed-time breaks on chosen weekdays, always skippable, with a prompt (Start now, Snooze 5, Skip today) for a late pick-up.
- Stats and Screen Score: local daily stats, the Stats page and Quick Look chips (screen time, breaks, score).
- Website stats (optional, per browser, domains only).
- Hooks: a shell command, AppleScript or Shortcut on break start, end, skip or snooze. Each run is killed after 30 s and at most 4 run at once.
- Shortcuts and Focus Filter: 8 App Intents. The Focus Filter pauses or stops Gaze during a Focus.
- Global hot keys (start break, snooze, pause or resume, start or stop).
- Command-line tool `gaze`, installed from Settings, Automation.
- Calendar Smart Pause (timed events with guests or a video-call link), with an option to hide event titles.
- Screen-share Smart Pause heuristic (best-effort).
- `gaze://presenting` and `gaze://settings` URL commands.
- README with self-signed local signing setup (`scripts/setup-signing.sh`).

### Changed

- Leaving office hours ends the session, and a break that spans the office start begins a fresh day when it ends.
- A quit during a break records its outcome and planned id at the next launch (hooks are not run).
- Starting a break closes an open planned prompt. During a planned heads-up, a plain break request starts the planned break and the Snooze hot key is ignored.
- Duplicate planned break ids are dropped when settings are validated. Hooks with blank actions are skipped.
- Calendar events are read for the next 60 s and matched per tick. `gaze://status` logs only the phase.

### Fixed

- Hooks run in their own process group and inherit only stdio, so a hung command or a background child is killed after 30 s.
- Stats: break time is counted, the app's own windows are excluded, and the Stats page refreshes only while it is visible.
- Website polling has a timeout, drops stale domains, and does not run while you are away.
- Hot keys: duplicate chords are rejected and modifiers are masked.
- Focus Filter logic and its launch reconcile; the CLI installer is safe and rounds fractional seconds up.
- Settings that contain bad v2 elements still load; non-finite planned durations are clamped.
- Reminders are held across breaks, and the reminder panel is centred.

### Known issues

- Release builds shipped without the AppIcon, the AccentColor and `gaze-cli.sh`, so the command-line installer failed in Release builds (fixed in 3.0.0).
- The screen-share heuristic can misfire after a screenshot or while QuickTime plays a movie.
- The Shortcuts and Focus Filter entries were not confirmed by an agent on a real system; the owner's checks are in `docs/superpowers/checklists/v2-acceptance.md`.

## [1.0.0] - 2026-12-13

The app bundle reported version `0.1.0`.

### Added

- Menu bar item with a countdown, a progress ring or an icon, and a right-click menu for snooze, skip and pause.
- Quick Look panel (left-click): a ring with the next break, Start break, Custom, Snooze, Pause, last away time and Settings.
- Scheduler with short and long breaks, a heads-up toast (Start now, Snooze), a cursor countdown pill, and a hold-off while you type.
- Five presets (Balanced, Deep Focus, Eye Care, Wellness, Classic Stretch), three difficulty levels and office hours.
- Break screen on every display, with 8 gradients, 3 animated backgrounds, your wallpaper, an image or a folder, plus dim and blur.
- Bundled quotes and break ideas, your own messages, and per-kind random or sequential order.
- Smart Pause: idle and away, calls (microphone and camera), video, fullscreen and games, deep-focus apps and "I'm presenting".
- Away detection: lock, sleep, screensaver and user switch count as a break, with undo.
- Settings window with a live preview, and settings export, import and restore defaults.
- Sounds: macOS system sounds or your own file for the heads-up, break start and break end, with a volume slider.
- Launch at login, a four-card onboarding with a demo break, and the `gaze://` URL scheme.
- Safety: emergency chord (hold ⌃⌥⌘⎋ for 3 s), a top-left long-press target (5 s), `gaze://emergency`, a hang watchdog, a maximum break lifetime, clean-exit tracking with a crash-loop safe mode, and a single-instance lock.

### Changed

- Menu Skip skips the next break and greys out when not allowed. Safe mode shows in the menu bar and Settings, with a Resume banner.
- The watchdog thread waits on a condition while no overlay is shown. Polling stops when no state can defer.
- URL-started breaks stay skippable in Hardcore.

### Fixed

- Break and toast panels survive Command-Tab and work while a modal file panel is open.
- Overlays are removed unconditionally by the emergency exit and torn down when no screens are present.
- Skip policies, snooze and preview rules, and pause-until-tomorrow edge cases.
- Office days and fallback hour are clamped. Time-zone changes update office hours without a relaunch.
- Listeners for microphone and camera detection really unregister. Video and fullscreen checks use the front window only.
- Folder backgrounds resolve off the main thread. Content picks avoid back-to-back repeats.
- Onboarding and Settings come to the front when macOS refuses to activate Gaze.

### Known issues

- Debug builds used about 90 MB of memory while working (the target was 80 MB); Release was not measured by an agent.
- Most owner checks in `docs/superpowers/checklists/v1-acceptance.md` (multi-display, fullscreen, sleep and lock, Zoom, YouTube) were not run at release.
