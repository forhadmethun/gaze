# Encouragement line on the break screen

Date: 2026-12-22. Status: approved by owner. Size: small change.

## Why

The break screen shows a headline (80 bundled messages, nearly all about resting) and an activity idea (30). The owner wants breaks to be encouraging too: proverbs, great quotes, productivity tips.

## Goals

- Every break shows one encouraging line with its author or origin, below the existing text.
- It works offline and appears with the rest of the break, never late.
- Optional variety from a free public API, off by default.

## Non-goals

- Changing the existing headlines, ideas or "My messages".
- Per-line switches, categories, favourites, a choice of API.

## What must not happen

- A break waits for the network, or shows an empty gap.
- Gaze connects to the network without the owner turning it on.
- A bundled quote is credited to someone who did not say it.

## Approaches

| | Approach | Trade-off |
|---|---|---|
| A | Bundled lines only | Simplest and private. Variety grows only with app updates. |
| B | API only | Most variety. Fails offline, unvetted, loses the no-network promise for everyone. |
| **C** | **Bundled lines, plus an optional background fetch** | **Picked by the owner.** Always works, variety on request. More code than A. |

## Design

### Break screen

```
        Look up. The room has been here all along.      headline, unchanged
           Make a cup of tea, away from the screen.     idea, unchanged

            "Fall seven times, stand up eight."         new, smaller and quieter
                     Japanese proverb
```

- At most two lines of text plus the credit. It shrinks to fit like the text above it.
- One pick per break, shared by every screen. Hidden during "Welcome back".
- VoiceOver reads the line and credit as one element.
- With no line available, or the switch off, the screen looks exactly as it does today.

### Bundled lines

- About 300 entries in a new `encouragements.json` (`text`, `by`), next to `quotes.json`. The existing file is untouched because settings disable its entries by index.
- Text is at most 90 characters. No duplicates.
- Mix: proverbs credited by origin, quotes from authors whose work is in the public domain, and short productivity tips written for Gaze (no credit).
- Each quote needs a known source work. Doubtful ones are dropped, even if that means fewer than 300. Sources are listed in `docs/encouragement-sources.md` for review.

### Rotation

- Random. No repeats until the whole pool has been shown, using the existing `MessagePicker` logic.
- History is stored in the existing `picker.json`. New fields must decode as optional, so an old file keeps its headline and idea history.

### Online fetch

- Source: `GET https://zenquotes.io/api/quotes`, which returns 50 quotes and needs no key. A sample on 2026-12-22 had 39 of 50 within 90 characters.
- When: right after the switch is turned on, then once every 24 hours while Gaze runs. After a failure, retry no sooner than 1 hour later.
- How: HTTPS, 15 second timeout, no cookies, response size capped. No user data is sent. ZenQuotes sees the IP address and the standard request headers.
- Keep only entries with non-empty text of at most 90 characters and a non-empty author. Skip the service's own notices (author `zenquotes.io`) and anything already held.
- Saved to `online-quotes.json` in the support folder: newest 500 at most. A missing or corrupt file counts as empty.
- Breaks read the saved file's contents from memory. They never trigger or wait for a fetch.
- Any failure is logged and otherwise silent.
- Turning the switch off stops fetching and deletes the saved quotes.
- The network code lives in the app target. Parsing, filtering and the "is a fetch due" rule live in `GazeCore`, where they can be tested without a network.

### ZenQuotes terms

- The API docs require attribution with a link back to `https://zenquotes.io/`. Settings shows "Inspirational quotes provided by ZenQuotes API" as a link, and a fetched line's credit reads "Author · ZenQuotes".
- The site terms allow personal, non-commercial use and forbid redistribution. So fetched quotes are never committed, bundled or exported. If Gaze is ever sold, this feature needs ZenQuotes' written permission or must be removed.

### Settings (Appearance › Messages)

- "Show encouragement": on by default.
- "Fetch new quotes online": off by default, disabled while the first switch is off. Caption: "Once a day, from ZenQuotes. They can see your IP address." plus the attribution link.
- With "Show encouragement" off, nothing is fetched.
- Settings files without these keys load with the defaults.

### Docs

- README intro and Privacy: Gaze makes no network connections unless "Fetch new quotes online" is on, and what that does.
- The same correction to the two "no network" lines in `2026-12-12-gaze-design.md`.
- CHANGELOG entry under Unreleased.

## Tests

- Bundled file: loads, at least 250 entries, length limit, no duplicates.
- Rotation: no repeats within a pass; an old `picker.json` keeps its history.
- Parsing: valid batch, notice entry, over-long, empty, malformed data, duplicates, 500 cap.
- Fetch timing: off, first time, within 24 hours, after a failure.
- Settings: old file gives the defaults; both switches round-trip.
- Break screen renders with and without a line, including the smallest supported size.
- By hand: one real fetch, and one break with Wi-Fi off.

## Left to the builder

Font sizes and spacing, type names, the timer used for the daily check.
