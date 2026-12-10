import Foundation

/// Fetches Arena class win/pick rates from HSReplay.
nonisolated struct HSReplayHeroStatsFetcher: HeroStatsFetcher {
    private let url = URL(string: "https://hsreplay.net/api/v1/arena/classes_stats/")

    func fetchStats() async throws -> [HeroStats] {
        guard let url else { throw CrawlerError.badResponse }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw CrawlerError.badResponse
        }
        return try Self.parse(data)
    }

    /// Decodes the `classes_stats` response, skipping class ids the app does not know.
    static func parse(_ data: Data) throws -> [HeroStats] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        return response.data.compactMap { entry in
            guard let heroClass = HeroClass(rawValue: entry.deck_class) else { return nil }
            return HeroStats(heroClass: heroClass,
                             winRate: entry.win_rate,
                             pickRate: entry.pick_rate,
                             numDrafts: entry.num_drafts)
        }
    }

    private struct Response: Decodable {
        let data: [Entry]
    }

    private struct Entry: Decodable {
        let deck_class: Int
        let win_rate: Double
        let pick_rate: Double
        let num_drafts: Int
    }
}
