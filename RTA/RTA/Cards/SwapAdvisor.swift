import Foundation

/// A deck card or redraft pick, as the swap advisor sees it.
nonisolated struct SwapCard: Sendable, Equatable {
    let id: String
    let name: String
    /// HearthArena score for the hero class; nil when the card is not on the tier list.
    let score: Double?
    let meta: CardMetadata?

    var cost: Int? { meta?.cost }
}

/// One suggested swap on the redraft discard screen: keep `incoming`, discard `outgoing`.
nonisolated struct SwapSuggestion: Sendable, Equatable, Identifiable {
    /// Position in the suggestion list; decks can hold two copies, so card ids alone may repeat.
    let index: Int
    var id: Int { index }
    let incoming: SwapCard
    let outgoing: SwapCard
    /// Why `outgoing` is a discard candidate, e.g. "No synergy", "3-drop crowded", "Score 58".
    let reasons: [String]

    /// Score gained by the swap; nil when either score is unknown.
    var scoreDelta: Double? {
        guard let new = incoming.score, let old = outgoing.score else { return nil }
        return new - old
    }
}

/// Picks which deck cards to discard for the redraft picks.
///
/// Each deck card gets a keep value: its HearthArena score, plus a bonus for synergy links with the
/// rest of the deck (new picks included), minus a penalty when its mana slot is crowded. The lowest
/// values are discarded; each is paired with the pick closest in mana cost, so the curve stays put.
nonisolated enum SwapAdvisor {
    /// Used when no deck card has a score; unrated cards otherwise get the deck's median.
    static let defaultScore: Double = 60
    static let linkBonus: Double = 3
    static let maxLinks = 5
    static let crowdPenalty: Double = 6

    static func suggest(deck: [SwapCard], picks: [SwapCard]) -> [SwapSuggestion] {
        let all = deck + picks
        let buckets = bucketCounts(all.compactMap(\.cost))
        let crowdedBuckets = Set(buckets.compactMap { bucket, count in
            Double(count) > crowdLimit(bucket: bucket, deckSize: all.count) ? bucket : nil
        })

        // An unrated card is unknown, not weak: the median keeps it out of the discards unless the rest is strong.
        let median = medianScore(deck.compactMap(\.score)) ?? defaultScore

        let evaluated = deck.enumerated().map { offset, card in
            let others = all.enumerated().filter { $0.offset != offset }.compactMap(\.element.meta)
            let links = card.meta.map { SynergyService.links(of: $0, with: others) }
            let crowded = card.cost.map { crowdedBuckets.contains(SynergyService.curveBucket($0)) } ?? false
            var value = card.score ?? median
            value += linkBonus * Double(min(links ?? 0, maxLinks))
            if crowded { value -= crowdPenalty }
            return (card: card, value: value, links: links, crowded: crowded)
        }

        // On equal value, discard a known-weak card before an unrated one.
        var discards = Array(evaluated.sorted {
            $0.value != $1.value ? $0.value < $1.value : ($0.card.score != nil && $1.card.score == nil)
        }.prefix(picks.count))
        var suggestions: [SwapSuggestion] = []

        for pick in picks.sorted(by: { ($0.score ?? median) > ($1.score ?? median) }) {
            guard !discards.isEmpty else { break }
            let best = discards.indices.min { lhs, rhs in
                let l = costDistance(pick, discards[lhs].card), r = costDistance(pick, discards[rhs].card)
                return l != r ? l < r : discards[lhs].value < discards[rhs].value
            }!
            let out = discards.remove(at: best)
            suggestions.append(SwapSuggestion(index: suggestions.count, incoming: pick, outgoing: out.card,
                                              reasons: reasons(card: out.card, links: out.links,
                                                               crowded: out.crowded, median: median)))
        }
        return suggestions
    }

    static func reasons(card: SwapCard, links: Int?, crowded: Bool, median: Double) -> [String] {
        var reasons: [String] = []
        // Strong cards need no synergy, so only call it out for below-median cards.
        if links == 0, let score = card.score, score < median { reasons.append("No synergy") }
        if crowded, let cost = card.cost {
            let bucket = SynergyService.curveBucket(cost)
            reasons.append("\(bucket == 7 ? "7+" : String(bucket))-drop crowded")
        }
        if let score = card.score {
            reasons.append("Score \(Int(score.rounded()))")
        } else {
            reasons.append("Unrated")
        }
        return reasons
    }

    /// A mana slot is crowded when it holds more than one card over the target curve scaled to the deck size.
    static func crowdLimit(bucket: Int, deckSize: Int) -> Double {
        (SynergyService.targetCurve[bucket] ?? 0) * Double(deckSize) / 30 + 1
    }

    static func medianScore(_ scores: [Double]) -> Double? {
        guard !scores.isEmpty else { return nil }
        let sorted = scores.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    static func bucketCounts(_ costs: [Int]) -> [Int: Int] {
        costs.reduce(into: [:]) { $0[SynergyService.curveBucket($1), default: 0] += 1 }
    }

    private static func costDistance(_ a: SwapCard, _ b: SwapCard) -> Int {
        guard let ca = a.cost, let cb = b.cost else { return 99 }
        return abs(SynergyService.curveBucket(ca) - SynergyService.curveBucket(cb))
    }
}
