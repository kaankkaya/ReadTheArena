import Foundation

/// `RatingDataSource` backed by heartharena.com/tierlist.
/// Ratings are fetched once at launch and cached in memory for 24 hours.
actor HearthArenaDataSource: RatingDataSource {
    private let crawler = HearthArenaCrawler()
    /// Tab slug → card name → rating.
    private var tabs: [String: [String: CardRating]] = [:] {
        didSet {
            idIndex = tabs.mapValues { ratings in
                Dictionary(ratings.values.map { ($0.card.id, $0) }, uniquingKeysWith: { first, _ in first })
            }
            cards = Array(Dictionary(tabs.values.flatMap(\.values).map { ($0.card.name, $0.card) },
                                     uniquingKeysWith: { first, _ in first }).values)
        }
    }
    private var idIndex: [String: [String: CardRating]] = [:]
    private var cards: [Card] = []
    private var lastFetched: Date?

    private var isCacheStale: Bool {
        guard let lastFetched else { return true }
        return Date().timeIntervalSince(lastFetched) > 86_400
    }

    func rating(for cardName: String, heroClass: HeroClass?) async throws -> CardRating? {
        try await ensureFresh()
        return lookup(in: tabs, key: cardName, heroClass: heroClass)
    }

    func rating(forCardID cardID: String, heroClass: HeroClass?) async throws -> CardRating? {
        try await ensureFresh()
        return lookup(in: idIndex, key: cardID, heroClass: heroClass)
    }

    func allCards() async throws -> [Card] {
        try await ensureFresh()
        return cards
    }

    /// Forces a re-fetch regardless of cache age.
    func refresh() async throws {
        tabs = try await crawler.fetchRatings()
        lastFetched = Date()
    }

    private func ensureFresh() async throws {
        if isCacheStale { try await refresh() }
    }

    // Class tab first, then the generic tab (neutrals). Class cards only appear in their own class tab,
    // so without a known hero class fall back to whichever tab has the card.
    private func lookup(in index: [String: [String: CardRating]], key: String, heroClass: HeroClass?) -> CardRating? {
        if let heroClass, let rating = index[heroClass.tierListSlug]?[key] { return rating }
        if let rating = index[HearthArenaCrawler.genericTab]?[key] { return rating }
        return index.keys.sorted().lazy.compactMap { index[$0]?[key] }.first
    }
}
