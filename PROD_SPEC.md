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
| Rating source | Menu bar picker: HearthArena (default), HSReplay (Arena) or HSReplay (Underground); saved in UserDefaults |
| Overlay display | Render pick ratings as a transparent overlay on the game window |
| Draft tracking | Tail Hearthstone's `Arena.log` to track hero, picks and deck; menu bar shows class, card count and average rating |
| Hero stats | On the hero (class) selection screen, show each offered class's Arena win rate and pick rate |
| Legendary packages | Under a legendary option, its package (the cards that come with it) with each card's score and the package's HSReplay win rate |
| Mana curve | Right of the draft options: the deck's curve (≤1 … 7+, duplicates included) against the target Arena curve; option costs highlighted |
| Redraft swaps | On the redraft discard screen ("Discard 5 cards from your deck"), a panel at the right edge of the game window pairs each new pick with the deck card to discard |
| Synergy hints | Under each offered card, chips show its tribe, spell school, card type and keyword synergy with the cards already drafted and whether it fills a gap in the mana curve |
| Auto-hide | Overlay disappears when the draft screen is no longer visible |

### Post-MVP

- Draft history log (cards seen, picks made, final deck)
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

Some cards (e.g. event cards like Sands of Time) are missing from the class tabs and only appear in the changelog table; its newest "After" score fills those gaps per class and never overrides a tab score.

### HSReplay card stats (alternative source)

`GET https://hsreplay.net/api/v1/arena/card_stats/free/?ArenaGameTypeFilter=ArenaGameTypeFilter.BGT_ARENA` (or `BGT_UNDERGROUND_ARENA`) — the free endpoint hsreplay.net/arena/cards uses. JSON, no auth: `data` maps a class key (`PALADIN`, `DEATHKNIGHT`, …, `ALL`) to `{card_id, win_rate, num_games, popularity, …}`. Card ids match Arena.log; names come from HearthstoneJSON. It also covers legendary-package cards (`package_only`) that HearthArena does not list.

| Step | Detail |
|---|---|
| Sample size | Cards with fewer than 30 games are skipped; others are shrunk toward the class median with a 200-game prior |
| Points | `75 + (winRate − classMedian) × 7`, so tiers, "best pick" and swap logic work on the same scale as HearthArena |
| Display | The badge shows the raw win rate (e.g. `55.5%`) instead of points |
| Lookup | Hero class key, then `ALL` |
| Cache | In memory for 24 hours; fetched only while selected (or on "Refresh Ratings") |
| Switching | The new source is loaded first; on failure the previous one stays. If the saved source fails at launch, HearthArena is used |
| Live update | After a switch, the overlay on screen (or hidden for focus) is re-rated in place: the same draft options are looked up in the new source and synergy chips recomputed; swap suggestions are recomputed. No OCR is needed; if an option is missing from the new source, the screen is re-read. Hero stats do not depend on the source |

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

### Card metadata (HearthstoneJSON)

Synergy hints need card details that the tier list does not have. They come from **HearthstoneJSON**: `GET https://api.hearthstonejson.com/v1/latest/enUS/cards.collectible.json` (JSON, no auth, ~3 MB).

| Step | Detail |
|---|---|
| Fetch | `URLSession` GET; only `id`, `dbfId`, `name`, `cost`, `type`, `races`/`race`, `spellSchool`, `mechanics`, `text` are kept |
| Cache | Written to `Application Support/<bundle id>/card_metadata.json` with a `fetchedAt` timestamp |
| Refresh rule | Refetched when the cache is missing or older than 7 days. A failed fetch is not retried for 1 hour; stale data is used meanwhile |
| Manual | Menu bar item "Refresh Synergy Data" forces a refetch |

Card ids match both `Arena.log` picks and HearthArena card image ids.

Synergy rules (`SynergyService`), shown as chips under each rating badge; the HearthArena score itself is never changed.

Each **topic** has *members* (cards that provide it) and *payoffs* (cards that reward it):

| Topics | Members | Payoffs |
|---|---|---|
| Tribes (Beast, Dragon, Mech, Murloc, Demon, Elemental, Pirate, Naga, Undead, Totem, Quilboar, Draenei) | Cards of the tribe (`ALL` counts for every tribe) or text that generates it ("Summon a 2/2 Dragon", "Discover a Beast") | Text that rewards it: "your/friendly/each X", "X you're holding/control", "if you're holding a X", "draw a X", "after you play a X", "for each X", "X costs"; Magnetic counts as a Mech payoff |
| Spell schools (Fire, Frost, Arcane, Nature, Shadow, Holy, Fel) | Spells of the school or text that generates them | Same wording with "X spell" |
| Spell | Spells or text that generates them | Spellburst, Spell Damage, or spell payoff wording (school-prefixed spells excluded) |
| Weapon | Weapons | "your weapon", "if you have a weapon", "draw a weapon" |
| Deathrattle, Battlecry, Secret | Cards with the keyword (Deathrattle/Secret also from text granting it) | Wording that names the keyword, after removing the card's own "Deathrattle:" / "Battlecry:" / "Secret:" label |
| Divine Shield, Taunt | Cards with the keyword (Divine Shield also from text granting it) | "minions with X", "loses X", "draw a X minion"; granting text is never a payoff |
| Overload, Freeze | Cards with the keyword or that freeze | "Overloaded" / "Unlock", "Frozen" |
| Excavate, Imbue, Starship | Cards with the keyword | Same as members: these cards reward each other |

| Chip | Rule |
|---|---|
| Payoff (e.g. `Dragon ×3`) | The option is a payoff and the deck has N members |
| Enabler (e.g. `Holy ↑2`) | The option is a member and the deck has N payoffs (not shown when the option is itself a payoff of the same topic) |
| `Curve ↑` | After 5+ picks, the deck has at least one card fewer at the option's cost than the target Arena curve predicts for its size |

At most 3 chips per card: strongest synergies first (higher count, payoffs before enablers on ties); a `Curve ↑` chip always keeps its slot.

### Legendary packages (HSReplay)

`GET https://hsreplay.net/api/v1/arena/card_packages/free/` (JSON, no auth): `data` maps a class key to `{package_key_card_id, package_card_ids, win_rate}`. Cached in memory for 24 hours (1 hour backoff on failure). A draft option whose card id (or name, for `CORE_` reprints) is a package key in the hero's class (then `ALL`) shows a "Package" tile: each package card with mana cost and score from the selected rating source ("–" if unrated), plus the package win rate (green ≥ 50%).

### Mana curve chart

Shown right of the draft options when the deck has cards. Buckets match the synergy curve (≤1, 2–6, 7+); costs come from HearthstoneJSON for the resolved deck (`Decks.log` when available, so duplicates count). Each bar has a white target tick (target Arena curve scaled to the deck's size); a bar at least one card under its target is orange, and buckets of the options on screen are gold.

### Redraft swap suggestions

After a loss the player redrafts: picks 5 new cards (logged as `Client chooses`), then discards 5 cards from the deck on an "Edit Your Deck" screen. The discard is **not** logged; the mode is already `ACTIVE_DRAFT_DECK` while that screen shows.

| Step | Detail |
|---|---|
| Log gate | `OnRedraftBegin` starts a redraft; its picks are tracked separately. Scene `DRAFT` + redraft picks + mode `ACTIVE_DRAFT_DECK` means the discard screen may be showing |
| OCR confirm | Every 2 s while gated, OCR looks for "Discard N cards". The panel is shown once, and hidden when the prompt disappears. After 15 misses without ever seeing it, OCR stops for that redraft |
| End | `Decks.log` "Finished Editing Deck" (newer than the last redraft pick) closes the discard screen; a deck snapshot after the redraft picks, `IN_REWARDS` or `NO_ACTIVE_DRAFT` ends the redraft |

Swap logic (`SwapAdvisor`), over the pre-redraft deck plus the new picks. The pre-redraft deck is the last `Decks.log` deck logged before `OnRedraftBegin` (duplicates included); without it, the Arena.log snapshot (duplicates once):

1. Keep value per deck card = HearthArena class score (the deck's median if unrated: unknown is not weak) + 3 × synergy links with the rest of the deck (picks included, capped at 5) − 6 when its mana slot is crowded (more than one card over the target curve scaled to the deck size).
2. The N lowest keep values are discarded (N = number of picks); on ties a rated card goes before an unrated one.
3. Picks, best score first, are each paired with the discard candidate closest in mana cost, so the curve stays put.
4. Each row shows `+ pick`, `− discard`, the score delta, and reasons: "No synergy" (only for below-median cards — strong cards need no synergy), "N-drop crowded", "Score X" / "Unrated".

### Decks.log

`Decks.log` (`[Decks]` logging) writes the full Arena deck as a deck code with its `# Deck ID` (same id as Arena.log):

- `Starting Arena Game With Deck:` — at every Arena game start.
- `Finished Editing Deck:` — when the redraft discard is confirmed; each discard click also logs a "Your deck doesn't care about Validity" warning.

Deck codes are decoded (`Deckstring`) and mapped to card ids via HearthstoneJSON `dbfId`. Arena.log deck snapshots list each card id once, so the logged deck code is the source of truth for the deck — card count, synergy counts and swap suggestions — whenever its timestamp is at least as new as the last card change in Arena.log. Log lines of one session share a clock (`HH:MM:SS.fffffff`), which orders events across files.

### Option recognition fallback

Card names sit on curved banners that OCR sometimes cannot read. When fewer than 3 options match by name, the option region's OCR lines (narrower than 0.2 of the window, below the title banner) are used without assuming a layout, so the normal draft and the legendary group screen (where each legendary sits among its package cards) both work. Candidates come from two places: a line that matches a card name, and any Arena-pool card (on the tier list) whose rules text words are ≥ 80% present in the lines, with at least 4 words (`CardTextMatcher.placedMatches`). Each candidate is placed at the mean x of the lines that share words with it. The best-supported candidates (full rules text first, then a readable name, then partial text) are kept if they are distinct and at least 0.1 apart; the overlay shows only when three remain, left to right.

### Arena.log

Hearthstone writes `Arena.log` to `/Applications/Hearthstone/Logs/Hearthstone_<timestamp>/` when `[Arena]` logging is enabled in `~/Library/Preferences/Blizzard/Hearthstone/log.config`. The app reads it read-only (sandbox temporary exception) and does not modify `log.config`.

- Logged: draft start, hero chosen, each pick (`Client chooses: Name (CARD_ID)`), full deck snapshot on resume, draft mode.
- Not logged: the three options currently offered — those still come from OCR.
- `LoadingScreen.log` gives scene changes (`OnSceneLoaded() … currMode=DRAFT`), but not picks.
- OCR gating: OCR runs only while scene is `DRAFT` and draft mode is `DRAFTING`/`REDRAFTING`, and only until the current options are recognized. A change in deck id, hero or pick count (from `Arena.log`) re-arms it. Only text left of the "Your Deck" list (normalized x < 0.72) is matched as options, so deck-list names never stand in for unreadable option names. Within 4 s of a pick, a card in the same slot as the previous overlay means the old options are still animating out; after that only an identical set counts as stale. Without logs, the app falls back to scanning every second.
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
