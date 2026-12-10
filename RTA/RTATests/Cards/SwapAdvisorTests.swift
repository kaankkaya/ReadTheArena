import XCTest
@testable import RTA

private func swapCard(_ id: String, cost: Int, score: Double?, races: [String] = [],
                      text: String = "") -> SwapCard {
    SwapCard(id: id, name: id, score: score,
             meta: CardMetadata(id: id, name: id, cost: cost, type: "MINION", races: races,
                                spellSchool: nil, mechanics: [], text: text))
}

final class SwapAdvisorTests: XCTestCase {
    func testDiscardsLowestScoresAndPairsByCost() {
        let deck = [
            swapCard("GOOD2", cost: 2, score: 95),
            swapCard("BAD2", cost: 2, score: 55),
            swapCard("GOOD5", cost: 5, score: 90),
            swapCard("BAD5", cost: 5, score: 50),
        ]
        let picks = [swapCard("NEW5", cost: 5, score: 85), swapCard("NEW2", cost: 2, score: 80)]
        let swaps = SwapAdvisor.suggest(deck: deck, picks: picks)
        XCTAssertEqual(Set(swaps.map { "\($0.incoming.id)>\($0.outgoing.id)" }), ["NEW5>BAD5", "NEW2>BAD2"])
    }

    func testSynergyProtectsLowScoreCard() {
        // The Dragon payoff scores lower, but links with two Dragons in the deck keep it.
        let deck = [
            swapCard("PAYOFF", cost: 3, score: 62, text: "Battlecry: If you're holding a Dragon, gain +2/+2."),
            swapCard("PLAIN", cost: 3, score: 66),
            swapCard("D1", cost: 4, score: 90, races: ["DRAGON"]),
            swapCard("D2", cost: 6, score: 90, races: ["DRAGON"]),
        ]
        let swaps = SwapAdvisor.suggest(deck: deck, picks: [swapCard("NEW", cost: 3, score: 80)])
        XCTAssertEqual(swaps.first?.outgoing.id, "PLAIN")
        XCTAssertEqual(swaps.first?.reasons.first, "No synergy")
        XCTAssertEqual(swaps.first?.scoreDelta, 14)
    }

    func testUnratedCardIsNotTreatedAsWeak() {
        let deck = [
            swapCard("UNRATED", cost: 1, score: nil),
            swapCard("A", cost: 2, score: 85),
            swapCard("B", cost: 3, score: 80),
            swapCard("WEAK", cost: 4, score: 66),
        ]
        let swaps = SwapAdvisor.suggest(deck: deck, picks: [swapCard("NEW", cost: 1, score: 90)])
        XCTAssertEqual(swaps.first?.outgoing.id, "WEAK")
    }

    func testStrongCardWithoutSynergyHasNoSynergyReason() {
        let reasons = SwapAdvisor.reasons(card: swapCard("S", cost: 1, score: 95), links: 0, crowded: false, median: 80)
        XCTAssertEqual(reasons, ["Score 95"])
    }

    func testCrowdedSlotIsFlagged() {
        let deck = (0..<8).map { swapCard("T\($0)", cost: 3, score: 80) } + [swapCard("X", cost: 7, score: 78)]
        let swaps = SwapAdvisor.suggest(deck: deck, picks: [swapCard("NEW", cost: 3, score: 85)])
        XCTAssertTrue(swaps.first?.reasons.contains("3-drop crowded") == true)
        XCTAssertTrue(swaps.first?.outgoing.id.hasPrefix("T") == true)
    }
}
