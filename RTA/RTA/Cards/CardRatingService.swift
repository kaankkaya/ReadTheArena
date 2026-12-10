import Foundation

actor CardRatingService {
    private let dataSource: any RatingDataSource
    /// Similarity threshold: 0.82 tolerates ~2-3 char OCR errors on typical card name lengths
    private let similarityThreshold = 0.82

    init(dataSource: some RatingDataSource) {
        self.dataSource = dataSource
    }

    /// Returns ratings for the given OCR strings using exact match first, fuzzy match as fallback.
    /// Scores are specific to `heroClass` when it is known.
    func ratings(for ocrTexts: [String], heroClass: HeroClass? = nil) async throws -> [CardRating] {
        let all = try await dataSource.allCards()
        var results: [CardRating] = []
        var usedIDs = Set<String>()

        for text in ocrTexts {
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean.count >= 3 else { continue }

            if let rating = try await dataSource.rating(for: clean, heroClass: heroClass), !usedIDs.contains(rating.id) {
                results.append(rating)
                usedIDs.insert(rating.id)
                continue
            }

            // Fuzzy fallback
            if let match = bestFuzzyMatch(for: clean, in: all, usedIDs: usedIDs),
               let rating = try await dataSource.rating(for: match.name, heroClass: heroClass) {
                results.append(rating)
                usedIDs.insert(rating.id)
            }
        }

        return results
    }

    /// Ratings for game card ids as logged in Arena.log; unknown ids are skipped.
    func ratings(forCardIDs cardIDs: [String], heroClass: HeroClass? = nil) async throws -> [CardRating] {
        var results: [CardRating] = []
        for id in cardIDs {
            if let rating = try await dataSource.rating(forCardID: id, heroClass: heroClass) { results.append(rating) }
        }
        return results
    }

    /// Names of every card on the tier list (the Arena card pool).
    func ratedCardNames() async throws -> Set<String> {
        Set(try await dataSource.allCards().map(\.name))
    }

    /// Looks a card up by id, then by exact name (log ids such as `CORE_…` can differ from tier list ids).
    func rating(forCardID cardID: String, name: String?, heroClass: HeroClass?) async throws -> CardRating? {
        if let rating = try await dataSource.rating(forCardID: cardID, heroClass: heroClass) { return rating }
        guard let name else { return nil }
        return try await dataSource.rating(for: name, heroClass: heroClass)
    }

    // MARK: - Fuzzy matching

    private func bestFuzzyMatch(for query: String, in cards: [Card], usedIDs: Set<String>) -> Card? {
        let q = Self.normalize(query)
        var bestCard: Card?
        var bestSim = similarityThreshold

        for card in cards {
            guard !usedIDs.contains(card.id) else { continue }
            let sim = similarity(q, Self.normalize(card.name))
            if sim > bestSim {
                bestSim = sim
                bestCard = card
            }
        }
        return bestCard
    }

    /// OCR often drops or invents punctuation ("Amitut, Keeper" → "Amrat Keeper"), so compare letters, digits and spaces only.
    static func normalize(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " })
    }

    /// Normalized similarity: 1 - (levenshtein / maxLength)
    private func similarity(_ a: String, _ b: String) -> Double {
        let dist = levenshtein(Array(a), Array(b))
        let maxLen = max(a.count, b.count)
        guard maxLen > 0 else { return 1.0 }
        return 1.0 - Double(dist) / Double(maxLen)
    }

    private func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        let m = a.count, n = b.count
        if m == 0 { return n }
        if n == 0 { return m }

        var prev = Array(0...n)
        var curr = [Int](repeating: 0, count: n + 1)

        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                curr[j] = a[i-1] == b[j-1]
                    ? prev[j-1]
                    : 1 + min(prev[j-1], prev[j], curr[j-1])
            }
            swap(&prev, &curr)
        }
        return prev[n]
    }
}
