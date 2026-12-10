import Foundation
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "CardPackageSource")

/// A legendary's package: the extra cards that come with it when picked, and the package's Arena win rate.
nonisolated struct CardPackage: Sendable, Equatable, Decodable {
    let package_key_card_id: String
    let package_card_ids: [String]
    let win_rate: Double?

    var keyCardID: String { package_key_card_id }
    var cardIDs: [String] { package_card_ids }
    var winRate: Double? { win_rate }
}

/// Legendary packages from HSReplay's free endpoint, per class, cached in memory for 24 hours.
actor CardPackageSource {
    private let metadata: any CardMetadataDataSource
    /// Class key (`PALADIN`, `ALL`) → package key card id → package.
    private var packages: [String: [String: CardPackage]] = [:]
    private var lastFetched: Date?
    private var lastFailure: Date?

    init(metadata: some CardMetadataDataSource) {
        self.metadata = metadata
    }

    /// The package led by `cardID` (or a card with the same name, e.g. a `CORE_` reprint), if any.
    func package(forCardID cardID: String, name: String?, heroClass: HeroClass?) async -> CardPackage? {
        await ensureFresh()
        let classKey = HSReplayCardStatsFetcher.classKey(for: heroClass)
        let allKey = HSReplayCardStatsFetcher.allClassesKey
        if let found = packages[classKey]?[cardID] ?? packages[allKey]?[cardID] { return found }
        guard let name, let index = try? await metadata.metadata() else { return nil }
        for key in [classKey, allKey] {
            if let found = packages[key]?.values.first(where: { index.card(id: $0.keyCardID)?.name == name }) {
                return found
            }
        }
        return nil
    }

    private func ensureFresh() async {
        if let lastFetched, Date().timeIntervalSince(lastFetched) < 86_400 { return }
        if let lastFailure, Date().timeIntervalSince(lastFailure) < 3_600 { return }
        do {
            packages = try await Self.fetch()
            lastFetched = Date()
        } catch {
            lastFailure = Date()
            log.error("Package fetch failed: \(error)")
        }
    }

    nonisolated static func fetch() async throws -> [String: [String: CardPackage]] {
        guard let url = URL(string: "https://hsreplay.net/api/v1/arena/card_packages/free/") else {
            throw CrawlerError.badResponse
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw CrawlerError.badResponse }
        return try parse(data)
    }

    nonisolated static func parse(_ data: Data) throws -> [String: [String: CardPackage]] {
        struct Response: Decodable { let data: [String: [CardPackage]] }
        return try JSONDecoder().decode(Response.self, from: data).data.mapValues { list in
            Dictionary(list.map { ($0.keyCardID, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }
}

/// What the draft overlay shows under a legendary option that comes with a package.
nonisolated struct PackageInfo: Sendable, Equatable {
    struct Entry: Sendable, Equatable, Hashable {
        let name: String
        let cost: Int?
        let rating: Double?
        let tier: CardRating.Tier?
        let label: String?
    }

    let cards: [Entry]
    /// Package win rate from HSReplay.
    let winRate: Double?

    /// Mean score of the rated package cards.
    var averageScore: Double? {
        let scores = cards.compactMap(\.rating)
        return scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
    }
}
