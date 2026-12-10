import Foundation

/// One card's Arena stats for one class from HSReplay.
nonisolated struct HSReplayCardStat: Sendable, Equatable, Decodable {
    let card_id: String
    let win_rate: Double?
    let num_games: Int?
    let popularity: Double?
}

/// Fetches per-class Arena card stats from HSReplay's free endpoint (the one hsreplay.net/arena/cards uses).
nonisolated struct HSReplayCardStatsFetcher: Sendable {
    enum GameType: String, Sendable {
        case arena       = "ArenaGameTypeFilter.BGT_ARENA"
        case underground = "ArenaGameTypeFilter.BGT_UNDERGROUND_ARENA"
    }

    let gameType: GameType

    /// HSReplay class key (`PALADIN`, `DEATHKNIGHT`, `ALL`) → card stats.
    func fetch() async throws -> [String: [HSReplayCardStat]] {
        var components = URLComponents(string: "https://hsreplay.net/api/v1/arena/card_stats/free/")
        components?.queryItems = [URLQueryItem(name: "ArenaGameTypeFilter", value: gameType.rawValue)]
        guard let url = components?.url else { throw CrawlerError.badResponse }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw CrawlerError.badResponse
        }
        return try Self.parse(data)
    }

    static func parse(_ data: Data) throws -> [String: [HSReplayCardStat]] {
        try JSONDecoder().decode(Response.self, from: data).data
    }

    /// HSReplay class key for a hero class; `ALL` when unknown.
    static func classKey(for heroClass: HeroClass?) -> String {
        guard let heroClass else { return allClassesKey }
        return heroClass.displayName.uppercased().replacingOccurrences(of: " ", with: "")
    }

    static let allClassesKey = "ALL"

    private struct Response: Decodable {
        let data: [String: [HSReplayCardStat]]
    }
}
