# Spike: lock-screen countdown pill (v3, spec §8.3.19)

## What it does
Under the `LOCKSCREEN_WIDGET` compile flag only. While the Mac is locked and a break is running, a 220x44 glass pill
("Break m:ss") shows on the main screen's lock screen, under the clock (`underClock`, default) or `abovePicture`. If the
break ends while locked it reads "Break finished" until unlock. It is removed on unlock. The work timer is frozen while
locked, so the pill never shows a work countdown. It is enabled by `"lockScreenWidget": true` in `settings.json`
(no Settings row: GazeUI has no access to the app's compile flags); placement is `"lockScreenWidgetPlacement"` (read only when the pill is created, so a change applies from the next lock).

Independent of the flag, every build shows the toast "Break finished while you were away" for 6 s after unlock when a
break was taken in full while the screen was locked (`LockNote`, public `com.apple.screenIsLocked/Unlocked` events).

## Symbols
Loaded with `dlopen`/`dlsym` from `/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight`; a missing symbol logs
and disables the widget. Signatures come from public reverse-engineering notes. **Verify them before the first run.**

- `SLSMainConnectionID() -> Int32`
- `SLSSpaceCreate(Int32, Int32 /*1*/, Int32 /*0*/) -> UInt64`
- `SLSSpaceSetAbsoluteLevel(Int32, UInt64, Int32 /*400*/)`
- `SLSShowSpaces(Int32, CFArray)` / `SLSHideSpaces(Int32, CFArray)`
- `SLSSpaceAddWindowsAndRemoveFromSpaces(Int32, UInt64, CFArray, Int32 /*7*/)`
- `SLSSpaceDestroy(Int32, UInt64)`

The window sets `canBecomeVisibleWithoutLogin = true`.

## How to run (owner only)
`make run-lockscreen` (Debug, `build/DerivedData-lockscreen`). Set `lockScreenWidget` to true in
`~/Library/Application Support/dev.gaze.Gaze.debug/settings.json`, start a break, lock the Mac.

## Kill criteria (spec §8.3.19)
If it needs SIP changes, crashes WindowServer, or breaks on a minor OS update, drop it.

## Owner results
| Check | Result | macOS version | Notes |
|---|---|---|---|
| Pill visible on lock screen (underClock) | | | |
| Pill visible (abovePicture) | | | |
| Disappears on unlock / break end | | | |
| Needs SIP change? | | | |
| WindowServer stable after 10 lock/unlock cycles | | | |
| Survives a minor OS update | | | |
