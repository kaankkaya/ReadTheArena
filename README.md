<p align="center">
  <img src="RTA/RTA/Assets.xcassets/AppIcon.appiconset/RTA-iOS-Default-1024x1024@1x.png" width="120" alt="ReadTheArena icon" />
</p>

<h1 align="center">ReadTheArena</h1>

<p align="center">
  A macOS overlay app that gives you real-time Arena card ratings — without ever leaving Hearthstone. 🃏
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-lightgray?logo=apple" />
  <img src="https://img.shields.io/badge/swift-6.0-orange?logo=swift" />
  <img src="https://img.shields.io/badge/status-early%20development-yellow" />
</p>

---

## ✨ What it does

ReadTheArena sits in your menu bar and watches for Hearthstone's Arena draft screen. The moment three cards appear, it:

1. 📸 **Captures** the Hearthstone window automatically
2. 🔍 **Reads** the card names using on-device OCR (Apple Vision)
3. 📊 **Looks up** each card's current rating from [HearthArena's tier list](https://www.heartharena.com/tierlist)
4. 🪟 **Overlays** the ratings directly on top of the game

No alt-tabbing. No manual input. Just draft better.

---

## 🖥 Demo

> Draft screen with ratings overlay (S / A / B badges appearing above the three choices)

<p align="center">
  <img src="RTA/RTA/Assets.xcassets/Mode_Classic.imageset/Mode_Classic (1).svg" width="64" alt="Mode Classic icon" />
</p>

---

## 🛠 How it works

```
Hearthstone comes to foreground
        ↓
Screen captured via ScreenCaptureKit
        ↓
Apple Vision OCR extracts card names
        ↓
Names matched against HearthArena tier list (fuzzy match)
        ↓
Overlay renders S / A / B / C / D / F ratings on screen
```

---

## ⚙️ Tech stack

| Layer | Technology |
|---|---|
| Language | Swift 6 |
| UI | SwiftUI + AppKit (`NSPanel` overlay) |
| Screen capture | ScreenCaptureKit |
| OCR | Apple Vision framework |
| Card ratings | heartharena.com/tierlist (HTML crawl) |
| HTML parsing | SwiftSoup |

---

## 🚀 Getting started

1. Clone the repo and open `RTA/RTA.xcodeproj` in Xcode
2. Build & run (⌘R)
3. Grant **Screen Recording** permission when prompted
4. Open Hearthstone and enter an Arena draft — the overlay appears automatically

---

## 📋 Requirements

- macOS 14 (Sonoma) or later
- Hearthstone running in windowed mode
- Screen Recording permission

---

## 📄 Docs

- [PROD_SPEC.md](PROD_SPEC.md) — full product specification
- [CLAUDE.md](CLAUDE.md) — tech stack & project structure
- [AGENTS.md](AGENTS.md) — AI agent behavior rules
