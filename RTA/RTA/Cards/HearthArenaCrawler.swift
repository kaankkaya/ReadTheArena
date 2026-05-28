import Foundation
import SwiftSoup
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "HearthArenaCrawler")

/// Fetches and parses the HearthArena tier list page.
actor HearthArenaCrawler {
    private let tierListURL = URL(string: "https://www.heartharena.com/tierlist")!

    func fetchRatings() async throws -> [String: CardRating] {
        let (data, response) = try await URLSession.shared.data(from: tierListURL)

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw CrawlerError.badResponse
        }

        guard let html = String(data: data, encoding: .utf8) else {
            throw CrawlerError.invalidEncoding
        }

        log.debug("HTML length: \(html.count) chars")
        return try parse(html: html)
    }

    private func parse(html: String) throws -> [String: CardRating] {
        let doc = try SwiftSoup.parse(html)
        // Structure: <dl class="card score_X"><dt class="CLASS rarity">Name</dt><dd class="score score_X">115</dd></dl>
        let cards = try doc.select("dl.card")
        log.debug("Found \(cards.count) dl.card elements")

        var ratings: [String: CardRating] = [:]

        for card in cards {
            guard
                let nameEl  = try? card.select("dt").first(),
                let scoreEl = try? card.select("dd.score").first()
            else { continue }

            let name      = try nameEl.text().trimmingCharacters(in: .whitespacesAndNewlines)
            let scoreText = try scoreEl.text().trimmingCharacters(in: .whitespacesAndNewlines)

            guard !name.isEmpty, let score = Double(scoreText) else { continue }

            // First class token on <dt> is the Hearthstone class (e.g. "death-knight")
            let dtClass   = (try? nameEl.attr("class")) ?? ""
            let hsClass   = dtClass.components(separatedBy: " ").first

            let cardModel = Card(
                id: name.lowercased().replacingOccurrences(of: " ", with: "-"),
                name: name,
                hearthstoneClass: hsClass
            )
            ratings[name] = CardRating(card: cardModel, score: score, tier: .init(score: score))
        }

        return ratings
    }
}

enum CrawlerError: Error {
    case badResponse
    case invalidEncoding
    case parseError
}
