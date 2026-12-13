# v3 acceptance checklist

## How to run

- Release: `make release` builds and copies to `/Applications/Gaze.app` (the owner runs it; agents never install). Run every check on that copy unless a row says Debug. Quit Gaze first when updating.
- Debug ("Gaze Dev", bundle `dev.gaze.Gaze.debug`): `make run`. URL helpers: `open -g "gaze-dev://break?seconds=N"`, `gaze-dev://emergency`. Release uses `gaze://`.
- Emergency chord: hold ⌃⌥⌘⎋ for 3 s. Also the corner long-press (5 s) and `gaze://emergency`.
- Result column: PASS / FAIL / notes. Blank = not yet run.

## Automated results (agent, 2026-12-14)

- `make test` twice: PASS both times, 477 tests in 41 suites.
- Debug, Release and `LOCKSCREEN_WIDGET` Debug builds: all `BUILD SUCCEEDED`, no warnings. Release was build-only (nothing copied to `/Applications`); the widget build was compiled, never launched.
- Resource check (Debug via `make run`, 10 min of 10 s `ps` samples, 61 samples; blink and posture reminders every 1 min with ripple; website stats OFF; `idleThreshold` 86400, `onboardingDone` true; support folder restored, no Gaze Dev left). Reminders fired every minute (log `reminders` lines); nobody watched the screen.

| Check | v3 | v2 baseline | Verdict |
|---|---|---|---|
| Average CPU | 0.62% (max 17.6%, reminder appearing) | 0.26% | under the 1% target, higher than v2 (the ripple, glass and textures cost some; the v2 run sampled 120 s, this one 10 min) |
| RSS | avg 70.1 MB, max 77.1 MB | avg 72.3 MB | on par |

- Owner: repeat on Release in Activity Monitor: `Release work CPU/RSS: ____`

## Reminders: ripple and glass

| Check | Build | Result |
|---|---|---|
| Ripple plays when a reminder appears and when an orb expands to a card; rings stay inside the orb | Release | |
| The ripple pops the whole reminder card, including the title and tick button: it looks right | Release | |
| macOS 26: orbs and cards are glass and morph into each other when folding and expanding | Release | |
| macOS 15 (or Increase Contrast): material or solid fallback, no glass | Release | |
| Reduce Motion: no rings, a short opacity pulse, cross-fades only | Release | |
| Optional: after `xcodebuild -downloadComponent MetalToolchain`, the ripple could switch to the spec's `layerEffect` shader (only the modifier body changes) | n/a | |

## Split-the-screen break

| Check | Build | Result |
|---|---|---|
| With Screen Recording granted, the halves slide apart over a still of the screen, on both displays | Release | |
| Unplug a display mid-break: panels rebuild, the break continues with the texture | Release | |
| Emergency chord during a split break ends it | Release | |
| Reduce Motion: cross-fade from the still to the texture | Release | |
| Without permission: the break shows the texture, no prompt appears | Release | |
| "Allow Screen Recording…" prompts once and the row updates; after denial "Open Privacy Settings" shows and "Quit and reopen Gaze after allowing" | Release | |
| macOS 15+ may show its periodic "continue to allow" Screen Recording alert at a split break start: acceptable | Release | |
| System Settings › Privacy › Screen Recording: no unexpected entry (an agent ran `screencapture` once during Task 3) | Release | |

## Textures

| Check | Build | Result |
|---|---|---|
| Linen, cutting mat, five leathers and brushed metal look right in light and dark; tiles repeat without seams | Release | |
| Textures work as plain backgrounds in the gallery | Release | |
| The app-wide accent colour is blue (the AccentColor asset started shipping in v3; v2 builds were missing all resources): it looks right, or ask to remove it | Release | |

## Lock Mac on break

| Check | Build | Result |
|---|---|---|
| Long only: a long break locks, a short one does not | Release | |
| All: short and long breaks lock | Release | |
| On the first real lock-on-break run: locking happens once and the display does not also sleep (SACLockScreenImmediate's return type is unverified) | Release | |
| The break continues and ends normally while locked; unlocking may need your password afterwards | Release | |
| No lock for custom, planned, URL, intent or demo breaks, or a break restored at launch | Release | |

## Away note and lock-screen widget

| Check | Build | Result |
|---|---|---|
| After a break that ends while locked, "Break finished while you were away" shows for 6 s after unlock | Release | |
| Lock-screen widget: verify the SkyLight signatures first (spike doc), then set `"lockScreenWidget": true` in settings.json, run `make run-lockscreen`, run the kill criteria, and fill the results into `docs/superpowers/spikes/2026-12-14-v3-lockscreen-widget.md` | Debug (LOCKSCREEN_WIDGET) | |

## Polish

| Check | Build | Result |
|---|---|---|
| Toast pinned to a second screen; then unplug that screen: toasts fall back to the active screen | Release | |
| Each Gaze sound (chime, bloom, pebble, bell, gong) at low and high volume | Release | |
| Icon looks right in Finder, Login Items and Settings › About (Gaze has no Dock icon) | Release | |
| `make dmg`, then drag-install from the dmg | Release | |
| `make release`, then Settings › Automation › install the `gaze` CLI: works now (v2 Release builds lacked gaze-cli.sh) | Release | |

## Carried from v2

| Check | Build | Result |
|---|---|---|
| SAFETY-CRITICAL: with user hot keys set, the emergency chord ⌃⌥⌘⎋ held 3 s still ends a break | Release | |
