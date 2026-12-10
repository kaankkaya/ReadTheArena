import Foundation

/// Card details from HearthstoneJSON that the tier list lacks; used for synergy hints.
nonisolated struct CardMetadata: Codable, Sendable, Equatable {
    let id: String
    let name: String
    let cost: Int?
    /// Raw HearthstoneJSON card type, e.g. `MINION`, `SPELL`, `WEAPON`.
    let type: String?
    /// Raw HearthstoneJSON race values, e.g. `DRAGON`, `MECHANICAL`, `ALL`.
    let races: [String]
    /// Raw HearthstoneJSON spell school, e.g. `HOLY`.
    let spellSchool: String?
    let mechanics: [String]
    /// Card text with markup removed.
    let text: String
    /// Numeric card id used in deck codes (`Decks.log`).
    var dbfId: Int? = nil
}

/// Lookup of card metadata by id, with a name fallback for ratings whose id came from a name slug.
nonisolated struct CardMetadataIndex: Sendable {
    let byID: [String: CardMetadata]
    let byName: [String: CardMetadata]
    let byDbfId: [Int: CardMetadata]

    init(_ cards: [CardMetadata]) {
        byID   = Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        byName = Dictionary(cards.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        byDbfId = Dictionary(cards.compactMap { card in card.dbfId.map { ($0, card) } },
                             uniquingKeysWith: { first, _ in first })
    }

    func card(id: String, name: String? = nil) -> CardMetadata? {
        byID[id] ?? name.flatMap { byName[$0.lowercased()] }
    }

    var isEmpty: Bool { byID.isEmpty }
}

/// Source of card metadata.
nonisolated protocol CardMetadataDataSource: Sendable {
    /// Returns cached metadata, fetching it when missing or stale.
    func metadata() async throws -> CardMetadataIndex
    /// Fetches fresh metadata regardless of cache age.
    func refresh() async throws
}

/// Performs the raw network fetch of card metadata.
nonisolated protocol CardMetadataFetcher: Sendable {
    func fetchCards() async throws -> [CardMetadata]
}
