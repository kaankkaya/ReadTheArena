# ReadTheArena — Product Specification

## Overview

ReadTheArena is a macOS overlay application for Hearthstone that assists players during the Arena draft phase. It automatically reads the three card choices from the screen, fetches their current meta ratings, and displays an overlay with pick recommendations — all without interrupting the game.

---

## Problem

Arena drafting requires knowledge of hundreds of cards and their relative strength in the current meta. New and intermediate players are at a significant disadvantage because:

- Card ratings change every patch
- Memorizing tier lists is time-consuming
- Third-party tier list websites require alt-tabbing out of the game

---

## Solution

A lightweight, always-on-top macOS overlay that:

1. Detects when the Arena draft screen is active
2. Reads the three card names from the screen using OCR
3. Looks up each card's current meta rating from a data source
4. Renders a transparent overlay on top of the game showing ratings and a recommended pick

The experience is entirely passive — the player never touches the app during a draft.

---

## Core Features

### MVP

| Feature | Description |
|---|---|
| Screen capture | Capture the Hearthstone window on demand or via polling |
| OCR card detection | Extract card names from the draft screen |
| Card rating lookup | Match extracted names to a rating/tier dataset |
| Overlay display | Render pick ratings as a transparent overlay on the game window |
| Draft tracking | Tail Hearthstone's `Arena.log` to track hero, picks and deck; menu bar shows class, card count and average rating |
| Hero stats | On the hero (class) selection screen, show each offered class's Arena win rate and pick rate |
| Auto-hide | Overlay disappears when the draft screen is no longer visible |

### Post-MVP

- Draft history log (cards seen, picks made, final deck)
- Synergy hints (e.g. "good with your current picks")
- User-configurable rating source (e.g. pick HSReplay vs. Hearth Arena data)
- Hotkey to show/hide overlay manually

---

## User Flow

```
Launch app → app runs in menu bar
   ↓
Player queues for Arena and reaches hero selection screen
   ↓
OCR detects the three offered class names → overlay shows each class's win rate + pick rate
   ↓
Player picks a hero and reaches draft screen
   ↓
App detects draft screen via screen capture
   ↓
OCR extracts three card names
   ↓
Card names are matched to rating dataset
   ↓
Overlay appears on top of Hearthstone with ratings + recommended pick
   ↓
Player makes pick → overlay hides → repeat for next pick (up to 30 picks)
   ↓
Draft complete → overlay stays hidden until next Arena run
```

---

## Non-Goals

- No deck tracker (out of scope for v1)
- No personal win-rate tracking or statistics dashboard (global class stats on the hero screen are in scope)
- No support for other game modes (Constructed, Battlegrounds, etc.)
- No Windows / Linux support

---

## Data Source

Card ratings are crawled from **[heartharena.com/tierlist](https://www.heartharena.com/tierlist)**.

### Approach

| Step | Detail |
|---|---|
| Fetch | `URLSession` GET request to `heartharena.com/tierlist` |
| Parse | HTML parsed with `SwiftSoup` to extract card names and scores, kept per tab (one per class + `any`) because neutral cards score differently per class |
| Class-specific score | Uses the hero class from `Arena.log`; falls back to `any`, then to the card's own class tab |
| Cache | In-memory cache valid for the app session; refreshed on next launch |
| Refresh trigger | App launch (or manual refresh via menu bar) |

### Why HearthArena

- Most widely used Arena tier list in the community
- Scores are numeric (0–100) which maps directly to `CardRating.score`
- Updated regularly after patches

### Caching Strategy

Ratings are fetched once at app launch and held in memory. A full re-fetch is triggered if:
- The cached data is older than 24 hours
- The user manually triggers a refresh from the menu bar

### `RatingDataSource` conformance

`HearthArenaDataSource` implements the `RatingDataSource` protocol. The rest of the app (including `CardRatingService`) is unaware of the source — the protocol boundary is preserved so the source can be swapped later.

### Hero stats (HSReplay)

Arena class win rates and pick rates come from **HSReplay**: `GET https://hsreplay.net/api/v1/arena/classes_stats/` (JSON, no auth; the endpoint used by hsreplay.net/arena).

| Step | Detail |
|---|---|
| Fetch | `URLSession` GET; `deck_class` ids map to `HeroClass` |
| Cache | Written to `Application Support/<bundle id>/hero_stats.json` with a `fetchedAt` timestamp |
| Refresh rule | Network is hit at most once per day: only when the on-disk data is missing or older than 24 hours. A failed fetch is not retried for 1 hour; stale data is used meanwhile |
| Trigger | Lazily, the first time the hero selection screen is detected |

Implemented by `HSReplayHeroStatsDataSource` (`HeroStatsDataSource` protocol) and `HeroStatsService`.

### Arena.log

Hearthstone writes `Arena.log` to `/Applications/Hearthstone/Logs/Hearthstone_<timestamp>/` when `[Arena]` logging is enabled in `~/Library/Preferences/Blizzard/Hearthstone/log.config`. The app reads it read-only (sandbox temporary exception) and does not modify `log.config`.

- Logged: draft start, hero chosen, each pick (`Client chooses: Name (CARD_ID)`), full deck snapshot on resume, draft mode.
- Not logged: the three options currently offered — those still come from OCR.
- `LoadingScreen.log` gives scene changes (`OnSceneLoaded() … currMode=DRAFT`), but not picks.
- OCR gating: OCR runs only while scene is `DRAFT` and draft mode is `DRAFTING`/`REDRAFTING`, and only until the current options are recognized. A change in deck id, hero or pick count (from `Arena.log`) re-arms it. Results containing the just-picked card are treated as stale. Without logs, the app falls back to scanning every second.
- Card ids are resolved to HearthArena ratings via the card render URL id on the tier list page.

### Dependencies

- `SwiftSoup` (SPM) — HTML parsing. This is the only external dependency in the project.

---

## Platform Requirements

- macOS 14 (Sonoma) or later — required by `SCScreenshotManager` (ScreenCaptureKit)
- Hearthstone running in windowed or borderless windowed mode
- Screen Recording permission granted to the app

---

## Success Metrics (MVP)

- App correctly identifies all three cards on the draft screen in ≥ 95% of captures
- Overlay appears within 2 seconds of the draft screen loading
- Zero false positives (overlay shown when not on draft screen)
- App uses < 5% CPU when idle, < 15% during active capture

---

## Open Questions

1. ~~Which rating data source to use?~~ → **heartharena.com/tierlist** (resolved)
2. Should OCR run locally (Vision framework) or via a cloud API?
3. What is the best trigger for screen capture — polling interval, accessibility events, or window focus detection?
4. How to handle cards whose OCR output doesn't match the dataset (fuzzy matching threshold)?
