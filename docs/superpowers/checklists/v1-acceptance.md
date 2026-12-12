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
