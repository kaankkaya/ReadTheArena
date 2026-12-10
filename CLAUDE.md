# ReadTheArena — Claude Code Context

## Agent Behavior

See [AGENTS.md](AGENTS.md) for all rules governing how agents must write code, handle architecture, run tests, and commit on this project.

### Response Style

- Do not describe what you changed unless the user explicitly asks.
- If you hit an error, report only the error.
- If the change succeeded and you noticed no problems, reply only with "Yapildi".

---

## Product

See [PROD_SPEC.md](PROD_SPEC.md) for the full product specification, user flow, feature list, and open design questions.

**TL;DR:** macOS overlay app that reads the Hearthstone Arena draft screen via OCR and shows card ratings as an in-game overlay so the player never has to alt-tab.

---

## Tech Stack

| Layer | Technology | Notes |
|---|---|---|
| Language | Swift 6 | Native macOS app, strict concurrency |
| UI framework | SwiftUI + AppKit | SwiftUI for overlay content, `NSPanel` for window management |
| Screen capture | ScreenCaptureKit (`SCScreenshotManager`) | macOS 14+, requires Screen Recording permission |
| Game logs | `Arena.log` + `LoadingScreen.log` + `Decks.log` tailing | Reads `/Applications/Hearthstone/Logs/Hearthstone_*/` (sandbox read-only temporary exception); gates OCR |
| OCR | Apple Vision (`VNRecognizeTextRequest`) | On-device, no API key needed |
| Card data | heartharena.com/tierlist (HTML crawl) | Fetched at launch, cached in memory for 24h |
| Card ratings (alt) | hsreplay.net `/api/v1/arena/card_stats/free/` (JSON) | Selectable in the menu (Arena / Underground); win rates mapped to points |
| Hero stats | hsreplay.net `/api/v1/arena/classes_stats/` (JSON) | Cached on disk, fetched at most once per day |
| Card metadata | api.hearthstonejson.com `cards.collectible.json` | Synergy hints; cached on disk, refetched weekly or from the menu |
| HTML parsing | SwiftSoup (SPM) | Only external dependency |
| Networking | URLSession | Built-in, no auth needed for tierlist page |
| Overlay window | `NSPanel` (non-activating, always-on-top) | Transparent, click-through, never steals focus |
| Persistence | UserDefaults (settings) | Minimal state; no database needed for MVP |
| Package manager | Swift Package Manager (SPM) | |

**Deployment target:** macOS 14.0 (required by `SCScreenshotManager`)

---

## Project Structure

```
RTA/
├── RTA.xcodeproj
├── RTA/
│   ├── RTAApp.swift          # @main App, MenuBarExtra, AppDelegate
│   ├── ContentView.swift     # Unused — can be deleted
│   ├── Capture/
│   │   ├── CaptureService.swift       # Protocol + CapturedFrame model
│   │   └── ScreenCaptureService.swift # ScreenCaptureKit actor
│   ├── GameLog/
│   │   ├── ArenaDraftState.swift      # Draft state model (hero, picks, mode)
│   │   ├── ArenaLogParser.swift       # Arena.log line parser
│   │   ├── ArenaLogSource.swift       # Protocol
│   │   ├── ArenaLogWatcher.swift      # Arena.log → ArenaDraftState
│   │   ├── SceneLogWatcher.swift      # LoadingScreen.log → current scene (HUB/DRAFT/GAMEPLAY)
│   │   ├── GameLogMonitor.swift       # Combines both; decides when OCR is needed
│   │   ├── DeckLogWatcher.swift       # Decks.log → logged Arena deck codes (full deck, duplicates)
│   │   ├── LogTime.swift              # Line timestamps to order events across log files
│   │   └── LogTailer.swift            # Incremental reader for newest session's log file
│   ├── OCR/
│   │   ├── OCRService.swift           # Protocol
│   │   └── VisionOCRService.swift     # Vision framework actor
│   ├── Cards/
│   │   ├── Card.swift                    # Card model
│   │   ├── CardRating.swift              # Rating + Tier model
│   │   ├── RatingDataSource.swift        # Protocol
│   │   ├── CardRatingService.swift       # Name-to-rating lookup actor
│   │   ├── HearthArenaCrawler.swift      # Fetches + parses heartharena.com/tierlist
│   │   ├── HearthArenaDataSource.swift   # RatingDataSource impl, 24h in-memory cache
│   │   ├── RatingSource.swift            # Menu-selectable rating source (UserDefaults)
│   │   ├── SwitchableRatingDataSource.swift # Forwards to the selected source
│   │   ├── HSReplayCardStatsFetcher.swift   # HSReplay card_stats/free fetch + parse
│   │   ├── HSReplayRatingDataSource.swift   # Win rates → points RatingDataSource
│   │   ├── DraftSummary.swift            # Menu bar deck summary (hero, count, avg score)
│   │   ├── HeroClass.swift               # Class enum (HSReplay deck_class ids)
│   │   ├── HeroStats.swift               # Win/pick rate model
│   │   ├── HeroStatsDataSource.swift     # HeroStatsDataSource + HeroStatsFetcher protocols
│   │   ├── HSReplayHeroStatsFetcher.swift    # HSReplay classes_stats fetch + parse
│   │   ├── HSReplayHeroStatsDataSource.swift # Disk cache, max one fetch per day
│   │   ├── HeroStatsService.swift        # Detects hero screen from OCR, returns stats
│   │   ├── CardMetadata.swift            # Metadata model, index, data source + fetcher protocols
│   │   ├── HearthstoneJSONFetcher.swift  # HearthstoneJSON fetch + parse
│   │   ├── HearthstoneJSONDataSource.swift # Disk cache, weekly refetch, manual refresh
│   │   ├── SynergyService.swift          # Tribe/school/keyword/curve synergy chips
│   │   ├── SwapAdvisor.swift             # Redraft: which deck card to discard for each pick
│   │   ├── Deckstring.swift              # Deck code decoder (dbfId + count)
│   │   ├── CardTextMatcher.swift         # Identifies an option by its rules text
│   │   ├── CardPackageSource.swift       # HSReplay legendary packages + PackageInfo
│   │   └── ManaCurve.swift               # Curve model + DraftDecorations
│   ├── Overlay/
│   │   ├── OverlayWindowController.swift  # NSPanel management (@MainActor)
│   │   ├── OverlayStyle.swift             # Shared panel/tile/tag/mana gem styling
│   │   ├── DraftOverlayView.swift         # SwiftUI rating badges
│   │   ├── HeroOverlayView.swift          # Hero win/pick rate badges
│   │   └── SwapOverlayView.swift          # Redraft swap panel (right edge of the window)
│   └── Assets.xcassets
└── RTATests/
    ├── GameLog/
    │   ├── ArenaLogTests.swift
    │   └── DeckLogTests.swift
    ├── OCR/
    │   └── VisionOCRServiceTests.swift
    └── Cards/
        ├── CardRatingServiceTests.swift
        ├── CardTextMatcherTests.swift
        ├── HearthArenaCrawlerTests.swift
        ├── HeroStatsTests.swift
        ├── HSReplayRatingTests.swift
        ├── PackageAndCurveTests.swift
        ├── SwapAdvisorTests.swift
        └── SynergyTests.swift
```

**Note:** Files in `Capture/`, `OCR/`, `Cards/`, `Overlay/`, and `RTATests/` were created on the filesystem. Add them to the Xcode project via **File → Add Files to "RTA"** (select the folders, check "Create groups").

---

## Key Constraints

- The overlay window must be click-through so it does not interfere with game input.
- Screen Recording permission must be requested gracefully with a clear explanation.
- Card name matching against the dataset must tolerate minor OCR errors (fuzzy match).
- The app must not noticeably affect game performance (CPU/memory budget: see PROD_SPEC.md).
- All service types are actors; UI types are `@MainActor`. Never mix layers.

---

## Development Commands

```bash
# Open in Xcode
open RTA/RTA.xcodeproj

# Build from CLI
xcodebuild -scheme RTA -configuration Debug build

# Run tests
xcodebuild test -scheme RTA -destination 'platform=macOS'
```
