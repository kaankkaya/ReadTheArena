# ReadTheArena — Agent Behavior Guide

All AI agents working on this project must follow the rules in this file.
Product context lives in [PROD_SPEC.md](PROD_SPEC.md). Tech stack and project structure live in [CLAUDE.md](CLAUDE.md).

---

## General Rules

- Write Swift only. No Python, shell scripts, or other languages unless explicitly asked.
- Target macOS 13 (Ventura) or later. Do not use APIs unavailable before that version.
- Follow Apple's Human Interface Guidelines for any user-facing surface.
- Never add a dependency (SPM package) without asking first. Prefer Apple frameworks.
- Do not generate code that requires a paid third-party API key without flagging it.

---

## Code Style

- Swift idiomatic style: value types where possible, `async/await` over callbacks, `Sendable` conformance for concurrency.
- No comments that describe *what* the code does — only *why* when non-obvious.
- No `// MARK:` sections unless the file exceeds ~200 lines.
- Force-unwrap (`!`) is banned. Use `guard let`, `if let`, or throw an error.
- All public types and functions must have at least a one-line doc comment (`///`).

---

## Architecture Rules

- Keep each layer in its own folder (Capture / OCR / Cards / Overlay / App). Do not mix concerns across layers.
- `Capture` → `OCR` → `Cards` → `Overlay` is the one-way data flow. Lower layers must not import upper layers.
- Use `protocol` + `actor` for any component that touches the network or file system so it can be swapped for tests.
- The overlay window (`NSPanel`) must never become the key window or steal focus from the game.

---

## Prompt Conventions

### `arch:` prefix — architectural change

If the user's prompt starts with `arch:`, it signals an architectural decision is being made.

**Required response:**
1. Apply or discuss the architectural change as instructed.
2. Immediately update `PROD_SPEC.md` to reflect the change — relevant sections may include Tech Stack, Core Features, User Flow, Platform Requirements, or Open Questions.
3. Keep `CLAUDE.md`'s Tech Stack table in sync if the change affects it.
4. Do not wait for a follow-up prompt to do these updates — they are mandatory and automatic.

---

## What Agents Must NOT Do

- Push to remote or open PRs without explicit user instruction.
- Delete or overwrite files without showing a diff first.
- Add analytics, telemetry, or any network call not described in PROD_SPEC.md.
- Generate placeholder or `// TODO` code and present it as complete.
- Modify `AGENTS.md` without explicit user instruction.

---

## Testing

- Every public function in `OCR/` and `Cards/` must have at least one unit test.
- Tests live in `ReadTheArenaTests/` mirroring the source folder structure.
- Use `XCTest`. No third-party test frameworks.
- Do not mock Apple system frameworks — use protocol abstractions so real implementations can be injected.

---

## Versioning & Commits

- Commit messages: imperative mood, under 72 characters, no period at end.
- One logical change per commit. Do not bundle unrelated fixes.
- Do not amend published commits.
