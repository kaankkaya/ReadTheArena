# ReadTheArena — Claude Code Context

## Agent Behavior

See [AGENTS.md](AGENTS.md) for all rules governing how agents must write code, handle architecture, run tests, and commit on this project.

---

## Product

See [PROD_SPEC.md](PROD_SPEC.md) for the full product specification, user flow, feature list, and open design questions.

**TL;DR:** macOS overlay app that reads the Hearthstone Arena draft screen via OCR and shows card ratings as an in-game overlay so the player never has to alt-tab.

---

## Tech Stack

> Update this section as the stack is decided or changes.

| Layer | Technology | Notes |
|---|---|---|
| Language | Swift | Native macOS app |
| UI framework | SwiftUI | Overlay window + menu bar icon |
| Screen capture | ScreenCaptureKit (macOS 12.3+) | Requires Screen Recording permission |
| OCR | Apple Vision framework (`VNRecognizeTextRequest`) | On-device, no API key needed |
| Card data | TBD — HSReplay API / local JSON bundle | Needs to stay current with patches |
| Overlay window | `NSPanel` (non-activating, always-on-top) | Transparent, click-through except for rating labels |
| Persistence | UserDefaults (settings) | Minimal state; no database needed for MVP |
| Package manager | Swift Package Manager (SPM) | |

---

## Project Structure

> Fill in once the Xcode project is scaffolded.

```
ReadTheArena/
├── ReadTheArena.xcodeproj
├── ReadTheArena/
│   ├── App/              # App entry point, menu bar setup
│   ├── Capture/          # Screen capture logic (ScreenCaptureKit)
│   ├── OCR/              # Vision framework text recognition
│   ├── Cards/            # Card model, rating lookup, data source adapter
│   ├── Overlay/          # SwiftUI overlay window and views
│   └── Resources/        # Assets, bundled card data JSON (if any)
└── ReadTheArenaTests/
```

---

## Key Constraints

- The overlay window must be click-through so it does not interfere with game input.
- Screen Recording permission must be requested gracefully with a clear explanation.
- Card name matching against the dataset must tolerate minor OCR errors (fuzzy match).
- The app must not noticeably affect game performance (CPU/memory budget: see PROD_SPEC.md).

---

## Development Commands

> Add build/test/run commands once the project is set up.

```bash
# Open in Xcode
open ReadTheArena.xcodeproj

# Build from CLI
xcodebuild -scheme ReadTheArena -configuration Debug build

# Run tests
xcodebuild test -scheme ReadTheArena -destination 'platform=macOS'
```
