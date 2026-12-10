import Foundation

/// Menu bar summary of the current Arena deck.
nonisolated struct DraftSummary: Sendable, Equatable {
    let heroClass: HeroClass?
    let cardCount: Int
    let isDrafting: Bool
    /// Mean HearthArena score of the cards that have a rating; nil if none do.
    let averageScore: Double?

    /// One-line description for the menu, e.g. "Paladin · 14/30 · Avg 78".
    var label: String {
        var parts = [heroClass?.displayName ?? "Arena", "\(cardCount)/30"]
        if let averageScore { parts.append(String(format: "Avg %.0f", averageScore)) }
        return parts.joined(separator: " · ")
    }

    /// Builds a summary from log state and the ratings resolved for its cards.
    /// `cardCount` overrides the Arena.log count when the full deck is known from `Decks.log`.
    static func make(from state: ArenaDraftState, cardCount: Int? = nil, ratings: [CardRating]) -> DraftSummary {
        let scores = ratings.map(\.score)
        return DraftSummary(
            heroClass: state.heroCardID.flatMap(HeroClass.init(heroCardID:)),
            cardCount: cardCount ?? state.cards.count,
            isDrafting: state.isDrafting,
            averageScore: scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
        )
    }
}
