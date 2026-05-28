import Foundation

/// `RatingDataSource` backed by heartharena.com/tierlist.
/// Ratings are fetched once at launch and cached in memory for 24 hours.
actor HearthArenaDataSource: RatingDataSource {
    private let crawler = HearthArenaCrawler()
    private var cache: [String: CardRating] = [:]
    private var lastFetched: Date?

    private var isCacheStale: Bool {
        guard let lastFetched else { return true }
        return Date().timeIntervalSince(lastFetched) > 86_400
    }

    func rating(for cardName: String) async throws -> CardRating? {
        try await ensureFresh()
        return cache[cardName]
    }

    func allCards() async throws -> [Card] {
        try await ensureFresh()
        return cache.values.map(\.card)
    }

    /// Forces a re-fetch regardless of cache age.
    func refresh() async throws {
        cache = try await crawler.fetchRatings()
        lastFetched = Date()
    }

    private func ensureFresh() async throws {
        if isCacheStale { try await refresh() }
    }
}
