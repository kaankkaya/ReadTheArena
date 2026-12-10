import Foundation

/// A card in the current Arena deck, as reported by `Arena.log`.
nonisolated struct DraftedCard: Sendable, Equatable {
    let cardID: String
    /// Only present for picks made this session; resumed deck contents are logged as ids only.
    let name: String?
}

/// Arena draft progress reconstructed from `Arena.log`.
nonisolated struct ArenaDraftState: Sendable, Equatable {
    var deckID: String?
    var heroCardID: String?
    var heroName: String?
    /// Raw `SetDraftMode` value, e.g. `DRAFTING`, `ACTIVE_DRAFT_DECK`, `NO_ACTIVE_DRAFT`.
    var mode: String?
    var cards: [DraftedCard] = []
    /// True between `OnRedraftBegin` and the next deck snapshot that follows the redraft picks.
    var inRedraft = false
    /// Cards picked during the current redraft; they are also appended to `cards`.
    var redraftPicks: [DraftedCard] = []
    /// Log time (seconds since midnight) of the last change to `cards`.
    var cardsChangedAt: Double?
    /// Log time of the current redraft's `OnRedraftBegin`.
    var redraftBeganAt: Double?

    /// True while the player is building a deck (first draft or redraft).
    var isDrafting: Bool { mode == "DRAFTING" || mode == "REDRAFTING" }
    /// True when there is an Arena deck worth showing.
    var hasActiveDraft: Bool { deckID != nil && mode != "NO_ACTIVE_DRAFT" }

    /// Redraft picks are done but the discard ("Discard 5 cards from your deck") is not logged,
    /// so the player may be on the discard screen.
    var awaitsDiscard: Bool { inRedraft && !redraftPicks.isEmpty && mode == "ACTIVE_DRAFT_DECK" }

    /// The deck before the redraft picks: the cards the player can discard.
    /// Deck snapshots list each card id once, so duplicates appear a single time.
    var preRedraftCards: [DraftedCard] { Array(cards.dropLast(redraftPicks.count)) }
}
