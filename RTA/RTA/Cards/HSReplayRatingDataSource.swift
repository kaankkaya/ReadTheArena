import Foundation
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "HSReplayRatingDataSource")

/// `RatingDataSource` backed by HSReplay Arena card win rates, cached in memory for 24 hours.
///
/// Win rates are turned into HearthArena-like points so tiers, "best pick" and swap logic work unchanged:
/// small samples are shrunk toward the class median, then `points = 75 + (winRate − median) × 7`.
actor HSReplayRatingDataSource: RatingDataSource {
    /// Games of prior weight at the class median; a card needs many games to move far from it.
    static let priorGames = 200.0
    static let minGames = 30
    static let basePoints = 75.0
    static let pointsPerPercent = 7.0

    private let fetcher: HSReplayCardStatsFetcher
    private let metadata: any CardMetadataDataSource

    /// Class key → card id → rating.
    private var byID: [String: [String: CardRating]] = [:]
    /// Class key → card name → rating.
    private var byName: [String: [String: CardRating]] = [:]
    private var cards: [Card] = []
    private var lastFetched: Date?

    init(gameType: HSReplayCardStatsFetcher.GameType, metadata: some CardMetadataDataSource) {
        self.fetcher = HSReplayCardStatsFetcher(gameType: gameType)
        self.metadata = metadata
    }

    func rating(for cardName: String, heroClass: HeroClass?) async throws -> CardRating? {
        try await ensureFresh()
        return lookup(byName, key: cardName, heroClass: heroClass)
    }

    func rating(forCardID cardID: String, heroClass: HeroClass?) async throws -> CardRating? {
        try await ensureFresh()
        return lookup(byID, key: cardID, heroClass: heroClass)
    }

    func allCards() async throws -> [Card] {
        try await ensureFresh()
        return cards
    }

    func refresh() async throws {
        let stats = try await fetcher.fetch()
        let index = try await metadata.metadata()
        let built = Self.build(stats, index: index)
        byID = built.byID
        byName = built.byName
        cards = Array(Dictionary(built.byID.values.flatMap(\.values).map { ($0.card.name, $0.card) },
                                 uniquingKeysWith: { first, _ in first }).values)
        lastFetched = Date()
        log.debug("HSReplay ratings for \(self.cards.count) cards")
    }

    private func ensureFresh() async throws {
        if let lastFetched, Date().timeIntervalSince(lastFetched) < 86_400 { return }
        try await refresh()
    }

    private func lookup(_ index: [String: [String: CardRating]], key: String, heroClass: HeroClass?) -> CardRating? {
        index[HSReplayCardStatsFetcher.classKey(for: heroClass)]?[key]
            ?? index[HSReplayCardStatsFetcher.allClassesKey]?[key]
    }

    nonisolated static func build(_ stats: [String: [HSReplayCardStat]], index: CardMetadataIndex)
        -> (byID: [String: [String: CardRating]], byName: [String: [String: CardRating]]) {
        var byID: [String: [String: CardRating]] = [:]
        var byName: [String: [String: CardRating]] = [:]
        for (classKey, entries) in stats {
            let usable = entries.filter { ($0.num_games ?? 0) >= minGames && $0.win_rate != nil }
            guard let median = median(usable.compactMap(\.win_rate)) else { continue }
            for entry in usable {
                guard let rawWinRate = entry.win_rate, let meta = index.card(id: entry.card_id) else { continue }
                let games = Double(entry.num_games ?? 0)
                let winRate = (rawWinRate * games + median * priorGames) / (games + priorGames)
                let points = basePoints + (winRate - median) * pointsPerPercent
                let rating = CardRating(card: Card(id: entry.card_id, name: meta.name, hearthstoneClass: classKey),
                                        score: points, tier: .init(score: points), winRate: rawWinRate)
                byID[classKey, default: [:]][entry.card_id] = rating
                byName[classKey, default: [:]][meta.name] = rating
            }
        }
        return (byID, byName)
    }

    nonisolated static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}
