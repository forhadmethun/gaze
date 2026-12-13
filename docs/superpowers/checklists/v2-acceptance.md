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
