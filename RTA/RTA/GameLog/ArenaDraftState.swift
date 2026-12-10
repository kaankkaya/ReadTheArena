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

    /// True while the player is building a deck (first draft or redraft).
    var isDrafting: Bool { mode == "DRAFTING" || mode == "REDRAFTING" }
    /// True when there is an Arena deck worth showing.
    var hasActiveDraft: Bool { deckID != nil && mode != "NO_ACTIVE_DRAFT" }
}
