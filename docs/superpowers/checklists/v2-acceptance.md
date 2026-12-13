# v2 acceptance checklist

## How to run

- Release: `make release` builds and copies to `/Applications/Gaze.app` (owner runs it; the agent never installs). Each check below applies to that Release copy, signed with "Gaze Local Signing".
- Result column: PASS / FAIL / notes. Blank = not yet run.

## Task 1: App Intents and Focus Filter registration (owner)

| Check | Build | Result |
|---|---|---|
| Shortcuts app, search "Gaze": shows "Get Gaze Status" | Release `/Applications/Gaze.app`, signed "Gaze Local Signing" | |
| System Settings, Focus, any Focus, Add Filter: lists Gaze | Release `/Applications/Gaze.app`, signed "Gaze Local Signing" | |

If either is missing, v2 still ships the feature; note it as unverified (see `docs/superpowers/spikes/2026-12-13-v2-focus-filter.md`).

## Task 4: Reminders (owner)

| Check | Build | Result |
|---|---|---|
| Small, medium and large reminders look right (44 / 56 / 72 pt, title in SF Rounded at large) | Release | |
| A sticky card folds into a small orb when the next reminder arrives; clicking the orb expands it, its tick dismisses it | Release | |
| A reminder never appears over a break panel (sticky cards return after the break) | Release | |
| Reminders are not visible in a QuickTime screen recording | Release | |
| The card is centred under the menu bar (live run: window was a few pt narrower than the pre-layout size, so centring may be off by about 10 pt) | Release | |

## Task 6: Planned breaks UI (owner)

| Check | Build | Result |
|---|---|---|
| Sleep the Mac across a planned break's start, wake inside the window: one prompt (Start now / Snooze 5 / Skip today), no break panel without warning | Release | |
| Settings, Planned Breaks: Weekdays / Weekends / Every day presets set the weekday chips; chips toggle singly | Release | |
| A break starting 23:30 for 60 min shows the "Ends after midnight" badge and still runs | Release | |

## Task 9: Website stats (owner)

| Check | Build | Result |
|---|---|---|
| Settings, Stats: turning Safari on, then using Safari, prompts for Automation once | Release | |
| After browsing two sites for a minute, the Stats page lists both domains and no paths (after Task 10 adds the list) | Release | |
| Denying the Automation prompt shows "Needs permission" with an Open Settings button that opens Privacy & Security, Automation | Release | |
| Firefox is not offered in the browser list | Release | |
