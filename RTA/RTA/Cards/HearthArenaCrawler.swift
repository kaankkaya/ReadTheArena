import Foundation
import SwiftSoup
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "HearthArenaCrawler")

/// Fetches and parses the HearthArena tier list page.
actor HearthArenaCrawler {
    private let tierListURL = URL(string: "https://www.heartharena.com/tierlist")!

    /// Ratings per tier list tab: class slug (e.g. `mage`, `death-knight`) or `any` → card name → rating.
    func fetchRatings() async throws -> [String: [String: CardRating]] {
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

    /// Parses tier list HTML into ratings per tab.
    /// The page has one `<section class="tab tierlist" id="<class>">` per class plus `any`; neutral cards
    /// get a different score in each class tab, so tabs must not be merged.
    func parse(html: String) throws -> [String: [String: CardRating]] {
        let doc = try SwiftSoup.parse(html)
        let sections = try doc.select("section.tierlist[id]").filter { $0.id() != "change-log" }

        guard !sections.isEmpty else {
            return [HearthArenaCrawler.genericTab: try parseCards(in: doc)]
        }

        var result: [String: [String: CardRating]] = [:]
        for section in sections {
            result[section.id()] = try parseCards(in: section)
        }
        // Some cards (e.g. event cards like Sands of Time) are missing from the tabs and only appear in
        // the changelog; its "After" score fills those gaps without overriding any tab score.
        if let changeLog = try doc.select("section#change-log").first() {
            for (tab, ratings) in try parseChangeLog(in: changeLog) {
                result[tab, default: [:]].merge(ratings) { tabScore, _ in tabScore }
            }
        }
        log.debug("Parsed tabs: \(result.mapValues(\.count))")
        return result
    }

    // Structure: <dl class="card score_X"><dt class="CLASS rarity" data-card-image="…/ID.webp">Name</dt><dd class="score score_X">115</dd></dl>
    private func parseCards(in element: Element) throws -> [String: CardRating] {
        var ratings: [String: CardRating] = [:]

        for card in try element.select("dl.card") {
            guard
                let nameEl  = try? card.select("dt").first(),
                let scoreEl = try? card.select("dd.score").first()
            else { continue }

            // ownText() skips child badges like <span class="new">New</span>, which would otherwise end up in the name.
            let name      = nameEl.ownText().trimmingCharacters(in: .whitespacesAndNewlines)
            let scoreText = try scoreEl.text().trimmingCharacters(in: .whitespacesAndNewlines)

            guard !name.isEmpty, let score = Double(scoreText) else { continue }

            // First class token on <dt> is the card's own class (e.g. "death-knight", or "any" for neutral)
            let dtClass   = (try? nameEl.attr("class")) ?? ""
            let hsClass   = dtClass.components(separatedBy: " ").first

            let cardModel = Card(
                id: Self.cardID(fromImageURL: (try? nameEl.attr("data-card-image")) ?? "")
                    ?? name.lowercased().replacingOccurrences(of: " ", with: "-"),
                name: name,
                hearthstoneClass: hsClass
            )
            ratings[name] = CardRating(card: cardModel, score: score, tier: .init(score: score))
        }

        return ratings
    }

    // Row: <td class="classifications"><i class="class-icon paladin"></i>…</td><td class="card …" data-card-image="…/ID.webp">Name</td>
    //      <td>Class</td><td>Before</td><td>After</td><td>Change</td>. Updates are listed newest first.
    private func parseChangeLog(in element: Element) throws -> [String: [String: CardRating]] {
        var result: [String: [String: CardRating]] = [:]
        for row in try element.select("tr") {
            let cells = try row.select("td")
            guard cells.count >= 5,
                  let icon = try cells[0].select("i.class-icon").first(),
                  let tab = try icon.classNames().first(where: { $0 != "class-icon" })
            else { continue }
            let cardCell = cells[1]
            let name = cardCell.ownText().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty,
                  let score = Double(try cells[4].text().trimmingCharacters(in: .whitespacesAndNewlines)),
                  result[tab]?[name] == nil
            else { continue }
            let cardModel = Card(
                id: Self.cardID(fromImageURL: (try? cardCell.attr("data-card-image")) ?? "")
                    ?? name.lowercased().replacingOccurrences(of: " ", with: "-"),
                name: name,
                hearthstoneClass: tab
            )
            result[tab, default: [:]][name] = CardRating(card: cardModel, score: score, tier: .init(score: score))
        }
        return result
    }
}

extension HearthArenaCrawler {
    /// Tab with class-independent scores, used when the hero class is unknown.
    nonisolated static let genericTab = "any"

    /// Extracts the game card id from a render URL like `.../renders/enUS/BE_143.webp`, matching ids in Arena.log.
    nonisolated static func cardID(fromImageURL url: String) -> String? {
        guard let file = url.split(separator: "/").last, let dot = file.lastIndex(of: ".") else { return nil }
        let id = String(file[..<dot])
        return id.isEmpty ? nil : id
    }
}

enum CrawlerError: Error {
    case badResponse
    case invalidEncoding
    case parseError
}
