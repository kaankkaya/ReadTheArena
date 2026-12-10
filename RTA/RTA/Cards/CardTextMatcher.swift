import Foundation

/// Identifies a card from the OCR'd lines of its rules text, for when the name on the curved banner
/// cannot be read. The rules text box is flat and reads reliably.
nonisolated enum CardTextMatcher {
    /// Fraction of the card's text words that must appear in the OCR'd lines.
    static let minCoverage = 0.8
    /// Shorter texts ("Taunt", "Draw a card.") match too many OCR lines to be trusted.
    static let minTextWords = 4

    /// Returns the candidate whose rules text is best covered by `ocrLines`, or nil when no candidate
    /// is covered well enough or two different texts tie.
    static func bestMatch(ocrLines: [String], candidates: [CardMetadata]) -> CardMetadata? {
        let ocrWords = Set(ocrLines.flatMap(words))
        guard !ocrWords.isEmpty else { return nil }

        var best: (card: CardMetadata, coverage: Double, size: Int)?
        var tied = false
        for card in candidates {
            let cardWords = Set(words(card.text))
            guard cardWords.count >= minTextWords else { continue }
            let coverage = Double(cardWords.intersection(ocrWords).count) / Double(cardWords.count)
            guard coverage >= minCoverage else { continue }

            if let current = best {
                if coverage > current.coverage || (coverage == current.coverage && cardWords.count > current.size) {
                    best = (card, coverage, cardWords.count)
                    tied = false
                } else if coverage == current.coverage, cardWords.count == current.size,
                          card.text != current.card.text {
                    tied = true
                }
            } else {
                best = (card, coverage, cardWords.count)
            }
        }
        return tied ? nil : best?.card
    }

    /// An OCR line and its horizontal center (normalized).
    struct PlacedLine: Sendable {
        let text: String
        let x: CGFloat
    }

    struct PlacedMatch: Sendable {
        let card: CardMetadata
        let coverage: Double
        /// Mean x of the lines that share words with the card's text.
        let x: CGFloat
    }

    /// Every candidate whose rules text is covered by the lines (no layout assumed), placed where its
    /// supporting lines are. Lines of several cards may be mixed; placement keeps them apart.
    static func placedMatches(lines: [PlacedLine], candidates: [CardMetadata]) -> [PlacedMatch] {
        let lineWords = lines.map { Set(words($0.text)) }
        let allWords = lineWords.reduce(into: Set<String>()) { $0.formUnion($1) }
        guard !allWords.isEmpty else { return [] }

        var matches: [PlacedMatch] = []
        for card in candidates {
            let cardWords = Set(words(card.text))
            guard cardWords.count >= minTextWords else { continue }
            let coverage = Double(cardWords.intersection(allWords).count) / Double(cardWords.count)
            guard coverage >= minCoverage else { continue }
            let support = lines.indices.filter { lineWords[$0].intersection(cardWords).count >= min(2, lineWords[$0].count) }
            guard !support.isEmpty else { continue }
            let x = support.map { lines[$0].x }.reduce(0, +) / CGFloat(support.count)
            matches.append(PlacedMatch(card: card, coverage: coverage, x: x))
        }
        return matches
    }

    /// Lowercased words and numbers; punctuation and markup symbols are dropped.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}

/// A draft option candidate and where it sits on screen.
nonisolated struct PlacedOption: Sendable {
    /// A name read on one line; full-coverage rules text (priority 2) still wins over it.
    static let namePriority = 1.9

    let rating: CardRating
    let x: CGFloat
    let priority: Double

    /// Greedily keeps the highest-priority candidates that are at least `minGap` apart and distinct,
    /// returned left to right.
    static func pickSlots(_ candidates: [PlacedOption], count: Int, minGap: CGFloat) -> [PlacedOption] {
        var chosen: [PlacedOption] = []
        for candidate in candidates.sorted(by: { $0.priority > $1.priority }) {
            guard chosen.count < count,
                  !chosen.contains(where: { $0.rating.card.name == candidate.rating.card.name }),
                  chosen.allSatisfy({ abs($0.x - candidate.x) >= minGap }) else { continue }
            chosen.append(candidate)
        }
        return chosen.sorted { $0.x < $1.x }
    }
}
