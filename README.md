# ReadTheArena

A macOS overlay app that helps Hearthstone players make better draft decisions in Arena mode.

## What it does

ReadTheArena watches your screen during the Arena card selection screen. When three cards appear, it automatically recognizes them using OCR and looks up their current meta ratings — then displays an overlay directly on top of the game showing which card to pick and why.

No manual input required. Just play Arena and the app guides you in real time.

## How it works

1. The app captures the screen when a draft pick is detected
2. Card names are extracted via OCR
3. Each card is matched against an up-to-date tier list / rating source
4. An overlay renders the ratings over the three choices so you can decide at a glance

## Status

Early development. See [PROD_SPEC.md](PROD_SPEC.md) for the full product specification.
