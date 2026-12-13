# v1 acceptance checklist

## How to run

- Release: `make release` builds and copies to `/Applications/Gaze.app` (owner runs it; the agent never installs). Run every Spec §12 line below on that build.
- Debug ("Gaze Dev", bundle `dev.gaze.Gaze.debug`, support dir `~/Library/Application Support/dev.gaze.Gaze.debug/`): `make run`. URL helpers: `open -g "gaze-dev://break?seconds=N"`, `gaze-dev://emergency`, `gaze-dev://status`, `gaze-dev://debug/short?on=1`. Release uses `gaze://`.
- Emergency chord: hold ⌃⌥⌘⎋ for 3 s. Also the 44x44 pt corner long-press (5 s) and `gaze://emergency`.
- Per-task sections further down hold the detailed steps; the lines below cross-reference them.

## Automated results (agent, Debug build, 2026-12-13)

- `make test`: PASS, 230 tests in 19 suites, 0 failures (GazeKit: GazeCore, GazeSignals, GazeUI).
- Resource check (Debug build; Release should be lower). Targets: work under 1% CPU and under 80 MB; break under 15% CPU.

| Check | Result | Target | Verdict |
|---|---|---|---|
| Working, 60 s, 2 s samples | avg CPU 0.07% | < 1% | PASS |
| Working, max RSS | 90.4 MB | < 80 MB | MISS (Debug; re-check on Release) |
| Animated aurora break (40 s break, 30 s sampled), avg CPU | 14.71% (max 16.6%) | < 15% | PASS, marginal |
| Break, max RSS | 103.7 MB | n/a | info |

Owner: repeat the resource check on the Release build in Activity Monitor and record it here: `Release work CPU/RSS: ____  Release break CPU: ____`

## Spec §12 checklist (owner, Release in /Applications)

Result column: PASS / FAIL / notes. Blank = not yet run.

### Detection

| Line | Result | Detail |
|---|---|---|
| Zoom/Meet call | | Task 13 |
| YouTube in Safari, front and background | | Task 14 |
| YouTube in Chrome, front and background | | Task 14 |
| Fullscreen game on a notched display | | Task 14 |
| OBS recording | | |
| Keynote play | | Task 14 (fullscreen) |
| Talon/dictation ignored | | Task 13 |
| `caffeinate -d` running | PASS (automated: live Debug run, `caffeinate -d` did not defer a break, Task 14 report) | Task 14 |

### Safety

| Line | Result | Detail |
|---|---|---|
| Emergency chord while another app is active | | Task 10 (d) |
| Corner long-press while another app is active | | Task 10 (e) |
| Emergency via URL | PASS (automated: `gaze-dev://emergency` ended a break, Task 10 and Task 21 runs) | |
| Force Quit during a break (must not re-show) | | |
| Mac locked mid-break | | Task 11 |
| Sleep mid-break | | Task 11 |
| ⌘Tab during a break doesn't hide it | | Final review fix 1 |
| Break starting while a Settings file picker is open: Skip/⎋ still work | | Final review fix 2 |
| Snooze ▾ menu on the break screen appears above the panel (if not, report) | | |
| Time-zone change updates office hours without relaunch | | Final review fix 3 |
| Safe mode shows in the menu bar and Settings | | Final review fix 6 |

### Lifecycle

| Line | Result | Detail |
|---|---|---|
| Open from Finder while already running | | |
| Login launch | | Task 19 |
| Toggle Launch at login | | Task 19 |
| Logout | | Task 19 |
| `killall Gaze` while working (must not trigger safe mode) | | |
| Debug and Release running side by side | | Task 19 |
| SIGTERM clean exit | PASS (automated: Task 10 report) | |


## Spikes (owner)

`S=/private/tmp/claude-501/s/756537233905/scratchpad`

Rebuild (scratchpad may be gone): `mkdir -p $S && swiftc Spikes/hotkey.swift -o $S/hotkey && swiftc Spikes/panel.swift -o $S/panel`

- [ ] Hot key: run `$S/hotkey` with Terminal frontmost. Hold ⌃⌥⌘⎋ for 4 s. Expect `HELD` once, no Force Quit window.
- [ ] Hot key: 1 s tap. Expect `RELEASED` without `HELD`. No Input Monitoring prompt.
- [ ] Panel: run `$S/panel`, click into TextEdit and type during the 5 s delay. Expect the panel over TextEdit and the menu bar, `isKeyWindow=true NSApp.isActive=false`.
- [ ] Panel: press ⎋. Expect `keyCode 53`, panel closes, TextEdit is key again and typing continues.
- [ ] Panel: repeat over a fullscreen Safari window. Expect the panel above it.
- [ ] Panel (unlocked desktop): `$S/panel --selftest` and view `$S/panel-spike.png`.

## Task 9: menu bar and Quick Look (owner)

Run `make run` (Debug, "Gaze Dev").

- [ ] Status item shows the eye icon and `20m`, in SF Rounded with steady digits.
- [ ] ⌥-click, then Debug, then Short timers. Expect `0:29`, then a 1 s countdown. Below 10 min the title shows seconds.
- [ ] Left-click opens the Quick Look popover (340 pt, ring and countdown). A click outside closes it.
- [ ] Popover, then Pause, then 15 minutes. The title shows `Paused 15m`. Pause, then Resume, goes back to the countdown.
- [ ] Popover, then Custom…, set 1 min, then Start. The title counts the break down (no panel yet: Task 10).
- [ ] Right-click opens the menu: Snooze ▸ (1/5/15 min), Skip, Pause ▸, and "I'm presenting" (greyed out until Task 14).
- [ ] Debug, then Force state, then Safe mode. The item is icon only. The popover shows "Gaze recovered from a crash. Resume?" and Resume restarts the countdown.
- [ ] Set `"menuBarStyle": "progressRing"` in settings.json and relaunch. Expect a 14 pt ring that fills as work time passes. Then try `"icon"` (icon only) and `"text"` (text only).
- [ ] VoiceOver reads the status item as "Gaze, <time>".

## Task 10: break screen and safety (owner)

Run `make run` (Debug, "Gaze Dev"), then ⌥-click, Debug, Short timers (work 30 s, break 10 s).
Automated already (see task-10 report): emergency URL, watchdog abort, no break after relaunch, safe mode after two aborts, SIGTERM clean exit.

- [ ] (a) With two displays, the break covers every display, including over a fullscreen Safari window. TextEdit keeps focus after the break and typing continues.
- [ ] (b) Balanced: ⎋ does nothing for the first 5 s (Skip pill greyed), then skips. ⏎ ends the break once "End early" shows (80 % of the break).
- [ ] (c) Hardcore (`"difficulty": "hardcore"` in settings.json, relaunch): a scheduled break shows no pills, and ⎋ and ⏎ do nothing.
- [ ] (d) Holding ⌃⌥⌘⎋ for 3 s ends the break. A 1 s tap does not. No Force Quit window appears.
- [ ] (e) Long-press the invisible 44×44 pt target 16 pt from the top-left corner. A halo appears after 1 s; at 5 s the break ends. Releasing early does nothing.
- [ ] (g) Plug in or unplug an external display mid-break. Every screen stays covered, the countdown continues, and no panel is left on a removed screen.
- [ ] The break fades in (0.6 s), and at the end shows "Welcome back" for 2 s, then fades out (0.4 s). Emergency exit removes it at once.
- [ ] VoiceOver announces "Break started, 10 seconds" (Short timers) when the break begins.
- [ ] A click on a pill works on the first click, while another app is frontmost.

## Task 11: idle and away signals (owner)

Debug build, Short timers off, work 20 min.
- [ ] Lock the Mac for 30 s, then unlock. Quick Look shows "Last away 0m 30s · counted as break" and the menu bar resets to 20 min. Undo restores the previous value.
- [ ] Close the lid for 2 min, then open it and press a key. The break is credited (sleep is not counted as work).
- [ ] Start the screensaver, then dismiss it. Away is credited the same way.
- [ ] Fast-user-switch away and back. Away is credited.

## Task 12: toast, cursor countdown, hold-off (owner)

Run `make run`, then `open -g "gaze-dev://debug/short?on=1"` (or ⌥-click, Debug, Short timers: work 30 s, break 10 s, toast 10 s).
Automated already (see task-12 report): toast and pill windows appear at `.statusBar` level in the right places, TextEdit stays frontmost through toast, countdown and break, the compact pill returns at T−15 with default timers.
- [ ] Type in TextEdit while the toast shows. Keystrokes keep going to TextEdit.
- [ ] The toast looks right in light and dark: ring with seconds, "Short break soon", the line, Start now, Snooze ▾ with +1m/+5m/+15m.
- [ ] Start now starts the break. Snooze +1m moves the menu-bar time by 1 min.
- [ ] The cursor pill counts 5…1 next to the pointer with the digit morph and follows the pointer.
- [ ] Keep typing through T=0. The pill shows "Finishing up…" and the break starts 2 s after you stop.
- [ ] Put Safari in fullscreen. The toast and pill show over it.
- [ ] With VoiceOver on, the toast announces "Short break in 10 seconds".
- [ ] Overtime pill: keep a fullscreen app frontmost past the due by 10 min (default soft cap is 30 min). An amber pill "You've been going 10 min past your break" shows for 8 s.

## Task 13: microphone and camera (owner)

Run `make run`, then `open -g "gaze-dev://debug/short?on=1"`. Automated already (see task-13 report): attribution and ignore-matching unit tests; with no app using the mic or camera, the live signals report no hard reason.
- [ ] Join a FaceTime or Zoom test call. When a break is due, the menu bar shows "Meeting · FaceTime" (or "Meeting · zoom.us") and the break waits.
- [ ] Start a call during a break. The break ends at once.
- [ ] A Google Meet call in Safari shows "Meeting · Safari"; in Chrome, "Meeting · Google Chrome".
- [ ] Dictation via Superwhisper or Talon (if installed) does not defer the break. macOS system dictation is not in the default ignore list yet, so it does defer.
- [ ] Photo Booth's camera use shows "Camera · FaceTime HD Camera" (or the device's name).
- [ ] Add the camera's UID to `cameraIgnoreDeviceIDs` in settings.json and relaunch. Photo Booth no longer defers.

## Task 14: video, fullscreen, deep focus, presenting (owner)

Run `make run`, then `open -g "gaze-dev://debug/short?on=1"`. Automated already (see task-14 report): assertion parsing, holder ignore/own-pid/frontmost-only, notch and secondary-screen geometry, deep-focus modes; live, `caffeinate -d` did not defer a break and `presenting?on=1` deferred one with "Presenting" until `on=0` plus the 120 s cooldown.
Note: Smart Pause reasons are only polled within 2 min of a break, while deferred, or near the idle threshold. Use short timers.
- [ ] YouTube playing in Safari (frontmost): the menu bar shows "Video · Safari" and the break waits. With Safari in the background: no pause (default "frontmost only").
- [ ] YouTube in Chrome (frontmost) shows "Video · Google Chrome".
- [ ] Amphetamine or KeepingYouAwake on: no pause.
- [ ] A fullscreen game: "Gaming · <game>". A fullscreen app (Safari, Keynote) on the notched built-in display: "Fullscreen · <app>". Same on an external display.
- [ ] A zoomed (not fullscreen) window does not count, unless the Dock is hidden and it fills the screen (accepted).
- [ ] Add `{"bundleID":"com.apple.dt.Xcode","mode":"foreground"}` to `smartPause.deepFocusApps` in settings.json and relaunch. With Xcode frontmost: "Focus · Xcode". Switch away: the break comes after the cooldown.
- [ ] Mode `foregroundFullscreen`: only fullscreen Xcode defers. Mode `open`: any running Xcode defers.
- [ ] Right-click menu: "I'm presenting" shows a checkmark when on; the menu bar shows "Presenting" at the due time. Relaunching clears it.
- [ ] With video playing 31 min past due, the warning appears anyway (soft cap).

## Task 15: Settings window (owner)

Run `make run`, then open Settings from the Quick Look popover (or `open -g "gaze-dev://settings"`). Automated already (see task-15 report): preset normalization, debounced validated commit, export/import round trip, "Never" soft-deferral persisting, render smoke for every page; live, `gaze-dev://settings` opened an 880×600 window without a crash.
- [ ] Change one control on every page (General, Breaks, Smart Pause), quit, relaunch: every value is kept.
- [ ] Set Work to 5 min: the menu-bar countdown changes within 1 s.
- [ ] Pick the Deep Focus card, then change Short break: the Custom card lights up. Set the values back: Deep Focus lights up again.
- [ ] Switch menu-bar style Icon / Text / Icon + text / Ring: the item updates at once with no stray leading space. Hide menu bar icon: the item disappears; open the app again from Finder: Settings opens; un-hide: the item comes back.
- [ ] Office hours: the last checked day cannot be unchecked.
- [ ] The live preview (break screen + toast) changes as you edit break length, difficulty (Hardcore hides the pills), snooze options and heads-up time. "Preview break" shows a 5 s break.
- [ ] Mic ignore "Choose app…" opens /Applications and adds the bundle id. The camera list shows your cameras by name. Deep-focus "Add app…" adds a row with a mode picker.
- [ ] About: Export…, then change a value, then Import… the exported file: the old value is back. Import a non-JSON file: an alert, nothing changes. Restore defaults… asks first, then resets. Reveal settings file opens Finder on settings.json.
- [ ] Put Safari in fullscreen, open Settings from the popover: the window shows over it.
- [ ] With Debug short timers on, edit a setting: short timers stay in force.

## Task 16: Break backgrounds (owner)

Automated already: every gradient, animated preset and wallpaper (nil screen) renders; folder pick (images only, empty/missing falls back to slate); mesh points stay in the unit square and move; settings round trip, clamps (dim 0...0.8, blur 0...60) and a corrupt background decoding to the default. Live, `gaze-dev://break?seconds=10` then `gaze-dev://emergency` ran without a crash.
- [ ] Appearance page: each tile (8 gradients, 3 animated, wallpaper) shows and selects; the live preview follows.
- [ ] "Choose image…" and "Choose folder…" open pickers; the choice shows in the preview and a real break (folder: one image per break, the same on every display).
- [ ] Animated (Aurora, Nebula, Drift) drifts slowly in a real break; with Reduce Motion on it is still.
- [ ] Wallpaper: each display shows its own wallpaper, blurred. With a dynamic/aerial wallpaper it falls back to the slate gradient.
- [ ] Dim and blur sliders change every choice. Pick a huge photo: the break appears at once, the photo fades in after.
- [ ] An unreadable image or an empty/deleted folder shows the slate gradient, no crash.

## Task 17: Messages, quotes and break ideas (owner)

Automated already: 80 quotes (≤ 90 chars, unique) and 30 ideas (10 for long breaks), every idea symbol resolves on this Mac; random and sequential never repeat until a pass is done; empty pools fall back to "Look away from the screen."; long breaks prefer long ideas; pool edits (shrink, grow, out-of-range disabled indices) never crash or repeat early; `picker.json` round trips and a corrupt file gives a fresh picker; content settings round trip and decode tolerantly. Live, `gaze-dev://break?seconds=10` then `gaze-dev://emergency` ran without a crash and wrote `picker.json`.
- [ ] Read the quotes and ideas once (Appearance → Quotes / Break ideas): tone is calm and warm, nothing sounds borrowed.
- [ ] Each idea's symbol looks right next to its text, on macOS 15 too if you have a 15 machine.
- [ ] Break screen: headline and idea (with symbol) are the same on every display and stay put for the whole break.
- [ ] My messages: add, move up/down, remove (targets easy to hit); with quotes off and ideas off, breaks show only your messages; with everything empty, "Look away from the screen."
- [ ] "In order" mode walks my messages then quotes in list order; "Random" shows no repeat across consecutive breaks.
- [ ] Unchecking a quote or idea keeps it out of later breaks; the "n of 80 enabled" count follows.
- [ ] Heads-up lines: add two lines; successive toasts rotate through them. Remove all: the default line shows.
- [ ] A long break (preset with long breaks, Debug short timers) shows a long-break idea (walk, tea, stairs…).

## Task 18: Sounds (owner)

Automated already: sound settings round trip with non-default values; volume clamps to 0...1 (NaN to the default); an unreadable sound choice decodes to that event's default; the mute rule (hard reason in the activity, "I'm presenting", or deferred for a hard reason) is a tested pure function; blank message and toast rows survive validation and are filtered where used. Playback itself can't be asserted headless.
- [ ] General → Sounds: each event's picker lists the macOS system sounds plus None; ▶︎ plays the chosen sound at the slider volume.
- [ ] A work cycle (Debug short timers): heads-up, break start and break end each play their own sound.
- [ ] "I'm presenting" on: no sound at any event. ▶︎ preview still plays.
- [ ] In a call (mic or camera in use): no sound. A soft pause (video) does not mute.
- [ ] "Choose file…" with an aiff, wav, m4a and mp3: each plays; the file name shows in the picker; the choice persists across relaunch.
- [ ] Move or delete the chosen file: the event is silent, the app keeps running.
- [ ] Volume slider: 0 is silent, 1 is clearly louder than 0.6.
- [ ] Add a blank row in My messages or Heads-up lines: it stays after the 300 ms save; breaks and toasts never show an empty line.

## Task 19: Launch at login (owner)

Not run by the agent: these change system state.

- [ ] Debug build: General shows "Launch at login" disabled with "Available in the installed app".
- [ ] `make release` (builds and copies to /Applications), then open `/Applications/Gaze.app`.
- [ ] Enable the toggle. System Settings > General > Login Items lists Gaze. If it shows "Approve Gaze in Login Items", the button opens that pane; approve and reopen Settings: toggle is on.
- [ ] Log out and back in: Gaze starts, with state restored or credited as away.
- [ ] Disable the toggle: Gaze keeps running (a LaunchAgent would be killed). Quit Gaze: it does not relaunch.
- [ ] Toggle off in System Settings, reopen Gaze Settings: toggle shows off.
- [ ] A copy outside /Applications shows "Move Gaze to Applications to launch at login", toggle disabled.
- [ ] Debug and Release run side by side, each with its own `~/Library/Application Support/<bundle id>/`.

## Task 20: Onboarding (owner)

Automated already: each of the 4 cards renders in light and dark; paging clamps at both ends. Agent run: with the Debug support folder removed, launch logged "onboarding window shown" (the folder was restored afterwards).
- [ ] Fresh Debug support folder: the 560x460 glass welcome window opens on launch; the corners look right (no transparent sliver) on this macOS.
- [ ] Card 1: picking a preset highlights it and applies at once (Settings > Breaks shows it selected). Light and dark both read well.
- [ ] Card 2: menu-bar mock shown; the notch tip appears only on a notched Mac (or with one notched display attached).
- [ ] Card 3: Smart Pause and "no permissions" text. Card 4: "Try a 5-second break" runs a 5 s break above the window; the window is still there after it.
- [ ] Keys: Left/Right arrow go Back/Next, Return does Next, and Start on the last card. VoiceOver reads "Page 2 of 4" and the button labels.
- [ ] Start and the red button both close it; relaunch does not show it again.
- [ ] Settings > About > "Show welcome again" reopens it on card 1.
