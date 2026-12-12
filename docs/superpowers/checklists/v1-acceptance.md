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
