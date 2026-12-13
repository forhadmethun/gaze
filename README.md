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
| `make gen` | Regenerates `Gaze.xcodeproj` from `project.yml` |

The Debug app is separate from the installed one: bundle id `dev.gaze.Gaze.debug`, data in `~/Library/Application Support/dev.gaze.Gaze.debug/`, URL scheme `gaze-dev://`. It has a Debug menu with short timers.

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
