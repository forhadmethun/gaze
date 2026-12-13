# v1 acceptance checklist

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
