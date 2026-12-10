import Foundation

/// Forwards to the rating source selected in the menu; each source keeps its own cache.
actor SwitchableRatingDataSource: RatingDataSource {
    private(set) var source: RatingSource
    private let sources: [RatingSource: any RatingDataSource]

    init(source: RatingSource, sources: [RatingSource: any RatingDataSource]) {
        self.source = source
        self.sources = sources
    }

    private var current: any RatingDataSource {
        sources[source] ?? sources[.hearthArena]!
    }

    /// Switches source and loads its ratings; on failure the previous source stays active.
    func select(_ newSource: RatingSource) async throws {
        guard let next = sources[newSource] else { return }
        try await next.refresh()
        source = newSource
    }

    func rating(for cardName: String, heroClass: HeroClass?) async throws -> CardRating? {
        try await current.rating(for: cardName, heroClass: heroClass)
    }

    func allCards() async throws -> [Card] {
        try await current.allCards()
    }

    func rating(forCardID cardID: String, heroClass: HeroClass?) async throws -> CardRating? {
        try await current.rating(forCardID: cardID, heroClass: heroClass)
    }

    func refresh() async throws {
        try await current.refresh()
    }
}
