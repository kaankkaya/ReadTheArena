import Foundation

/// What the game logs say about the current screen.
nonisolated struct GameLogSnapshot: Sendable, Equatable {
    let scene: String?
    let draft: ArenaDraftState?
    /// Nil when `Decks.log` is missing.
    var decks: DeckLogState? = nil

    /// False when logging is disabled in log.config; callers should fall back to continuous OCR.
    var isAvailable: Bool { scene != nil && draft != nil }

    /// The player is on a screen that offers heroes or cards.
    var isChoosing: Bool { scene == "DRAFT" && draft?.isDrafting == true }

    /// The redraft discard screen may be showing; OCR confirms it.
    var mayBeDiscarding: Bool { scene == "DRAFT" && draft?.awaitsDiscard == true && !discardFinished }

    /// The deck logged in `Decks.log` for the current Arena deck, if any.
    var loggedDeck: LoggedDeck? {
        guard let id = draft?.deckID else { return nil }
        return decks?.decks[id]
    }

    /// `Decks.log` confirmed the redraft discard ("Finished Editing Deck" after the redraft picks).
    var discardFinished: Bool {
        guard let deck = loggedDeck, deck.kind == .finishedEditing, let draft, draft.awaitsDiscard else { return false }
        return deck.time >= (draft.cardsChangedAt ?? 0)
    }

    /// The logged deck code when it is at least as new as the last card change in `Arena.log`;
    /// it lists duplicates, unlike Arena.log deck snapshots.
    var currentDeckstring: String? {
        guard let deck = loggedDeck else { return nil }
        return deck.time >= (draft?.cardsChangedAt ?? 0) ? deck.deckstring : nil
    }

    /// The deck code logged before the current redraft began: the deck the player discards from.
    var preRedraftDeckstring: String? {
        guard let deck = loggedDeck, let draft, draft.inRedraft else { return nil }
        return deck.time <= (draft.redraftBeganAt ?? .infinity) ? deck.deckstring : nil
    }

    /// Identifies one redraft's discard step.
    var discardKey: String {
        guard let draft else { return "" }
        return "\(draft.deckID ?? "-")|" + draft.redraftPicks.map(\.cardID).joined(separator: ",")
    }

    /// Changes whenever a new set of options appears: draft start, hero pick, or card pick.
    var choiceKey: String {
        guard let draft else { return "" }
        return "\(draft.deckID ?? "-")|\(draft.heroCardID ?? "-")|\(draft.cards.count)"
    }
}

/// Combines `LoadingScreen.log` and `Arena.log` so OCR only runs when new options are on screen.
actor GameLogMonitor {
    private let scenes: SceneLogWatcher
    private let arena: ArenaLogWatcher
    private let decks: DeckLogWatcher

    init(logsRoot: URL = LogTailer.defaultLogsRoot) {
        scenes = SceneLogWatcher(logsRoot: logsRoot)
        arena  = ArenaLogWatcher(logsRoot: logsRoot)
        decks  = DeckLogWatcher(logsRoot: logsRoot)
    }

    /// Reads new lines from both logs.
    func poll() async -> GameLogSnapshot {
        GameLogSnapshot(scene: await scenes.poll(), draft: await arena.poll(), decks: await decks.poll())
    }
}
