import Foundation

/// Fetches collectible card metadata from HearthstoneJSON.
nonisolated struct HearthstoneJSONFetcher: CardMetadataFetcher {
    private let url = URL(string: "https://api.hearthstonejson.com/v1/latest/enUS/cards.collectible.json")

    func fetchCards() async throws -> [CardMetadata] {
        guard let url else { throw CrawlerError.badResponse }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw CrawlerError.badResponse
        }
        return try Self.parse(data)
    }

    /// Decodes the collectible card list, keeping only the fields synergy rules need.
    static func parse(_ data: Data) throws -> [CardMetadata] {
        try JSONDecoder().decode([Entry].self, from: data).compactMap { entry in
            guard let name = entry.name else { return nil }
            return CardMetadata(id: entry.id,
                                name: name,
                                cost: entry.cost,
                                type: entry.type,
                                races: entry.races ?? entry.race.map { [$0] } ?? [],
                                spellSchool: entry.spellSchool,
                                mechanics: entry.mechanics ?? [],
                                text: cleanText(entry.text ?? ""),
                                dbfId: entry.dbfId)
        }
    }

    /// Removes `<b>`-style tags, the `[x]` layout marker and line breaks.
    static func cleanText(_ raw: String) -> String {
        raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[x]", with: "")
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private struct Entry: Decodable {
        let id: String
        let name: String?
        let cost: Int?
        let type: String?
        let race: String?
        let races: [String]?
        let spellSchool: String?
        let mechanics: [String]?
        let text: String?
        let dbfId: Int?
    }
}
