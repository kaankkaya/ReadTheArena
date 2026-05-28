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
| Auto-hide | Overlay disappears when the draft screen is no longer visible |

### Post-MVP

- Draft history log (cards seen, picks made, final deck)
- Synergy hints (e.g. "good with your current picks")
- Class-specific rating adjustments
- User-configurable rating source (e.g. pick HSReplay vs. Hearth Arena data)
- Hotkey to show/hide overlay manually

---

## User Flow

```
Launch app → app runs in menu bar
   ↓
Player queues for Arena and reaches draft screen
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
- No win-rate tracking or statistics dashboard
- No support for other game modes (Constructed, Battlegrounds, etc.)
- No Windows / Linux support

---

## Data Source

Card ratings will be sourced from a public tier list or stats API (e.g. HSReplay.net, Heartharena, or a curated community dataset). The specific source is TBD and should be configurable so it can be swapped without changing core app logic.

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

1. Which rating data source to use as default, and how to keep it updated?
2. Should OCR run locally (Vision framework) or via a cloud API?
3. What is the best trigger for screen capture — polling interval, accessibility events, or window focus detection?
4. How to handle cards whose OCR output doesn't match the dataset (fuzzy matching threshold)?
