# ReadTheArena — Claude Code Context

## Agent Behavior

See [AGENTS.md](AGENTS.md) for all rules governing how agents must write code, handle architecture, run tests, and commit on this project.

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
| OCR | Apple Vision (`VNRecognizeTextRequest`) | On-device, no API key needed |
| Card data | heartharena.com/tierlist (HTML crawl) | Fetched at launch, cached in memory for 24h |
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
│   ├── OCR/
│   │   ├── OCRService.swift           # Protocol
│   │   └── VisionOCRService.swift     # Vision framework actor
│   ├── Cards/
│   │   ├── Card.swift                    # Card model
│   │   ├── CardRating.swift              # Rating + Tier model
│   │   ├── RatingDataSource.swift        # Protocol
│   │   ├── CardRatingService.swift       # Name-to-rating lookup actor
│   │   ├── HearthArenaCrawler.swift      # Fetches + parses heartharena.com/tierlist
│   │   └── HearthArenaDataSource.swift   # RatingDataSource impl, 24h in-memory cache
│   ├── Overlay/
│   │   ├── OverlayWindowController.swift  # NSPanel management (@MainActor)
│   │   └── DraftOverlayView.swift         # SwiftUI rating badges
│   └── Assets.xcassets
└── RTATests/
    ├── OCR/
    │   └── VisionOCRServiceTests.swift
    └── Cards/
        └── CardRatingServiceTests.swift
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
