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

    /// Lowercased words and numbers; punctuation and markup symbols are dropped.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}
