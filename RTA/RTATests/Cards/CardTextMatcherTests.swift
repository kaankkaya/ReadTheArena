import XCTest
@testable import RTA

private func meta(_ name: String, _ text: String) -> CardMetadata {
    CardMetadata(id: name, name: name, cost: 1, type: "SPELL", races: [], spellSchool: nil, mechanics: [], text: text)
}

final class CardTextMatcherTests: XCTestCase {
    private let candidates = [
        meta("Flash of Light", "Restore 4 Health. Draw a card."),
        meta("Arcane Intellect", "Draw 2 cards."),
        meta("Healing Touch", "Restore 8 Health. Draw a card."),
        meta("Taunt Guy", "Taunt"),
    ]

    func testMatchesByRulesText() {
        let match = CardTextMatcher.bestMatch(ocrLines: ["2", "Flash of Lght", "Restore 4 Health.", "Draw a card.", "Holy"],
                                              candidates: candidates)
        XCTAssertEqual(match?.name, "Flash of Light")
    }

    func testShortTextsAreIgnored() {
        XCTAssertNil(CardTextMatcher.bestMatch(ocrLines: ["Taunt"], candidates: candidates))
    }

    func testDifferentTextsThatTieAreRejected() {
        let tied = [meta("A", "Deal 2 damage to a minion."), meta("B", "Deal 2 damage to a minion twice.")]
        // Covers all of A and most of B: A wins (full coverage).
        XCTAssertEqual(CardTextMatcher.bestMatch(ocrLines: ["Deal 2 damage to a minion."], candidates: tied)?.name, "A")
        let same = [meta("C", "Gain 5 Armor and draw."), meta("D", "Draw and gain 5 Armor.")]
        XCTAssertNil(CardTextMatcher.bestMatch(ocrLines: ["Gain 5 Armor and draw."], candidates: same))
    }


    func testLegendaryScreenPlacement() {
        // Real OCR lines from the legendary group screen; Talanji's name is unreadable ("Cant of the Graves").
        let talanji = CardMetadata(id: "TIME_619", name: "Talanji of the Graves", cost: 4, type: "MINION", races: [],
                                   spellSchool: nil, mechanics: [],
                                   text: "Fabled. Battlecry: Draw Bwonsamdi (or resurrect him if he has died). Choose a Boon to give him.")
        let soul = CardMetadata(id: "CATA_EVENT_110", name: "Dragon Soul, Shattered", cost: 6, type: "SPELL", races: [],
                                spellSchool: nil, mechanics: [],
                                text: "Start of Game: Break into 6 Essences. Adjoining Essences are cast together.")
        let lines: [CardTextMatcher.PlacedLine] = [
            .init(text: "Cant of the Graves", x: 0.18), .init(text: "him if he has died). Choose", x: 0.18),
            .init(text: "Bwonsamdi (or resurrect", x: 0.18), .init(text: "Fabled. Battlecry: Draw", x: 0.18),
            .init(text: "a Boon to give him.", x: 0.18), .init(text: "Undead", x: 0.18),
            .init(text: "Break into 6 Essences.", x: 0.37), .init(text: "Adjoining Essences", x: 0.37),
            .init(text: "are cast together.", x: 0.37), .init(text: "Start of Game:", x: 0.37),
        ]
        let matches = CardTextMatcher.placedMatches(lines: lines, candidates: [talanji, soul])
        let byName = Dictionary(uniqueKeysWithValues: matches.map { ($0.card.name, $0) })
        XCTAssertEqual(byName["Talanji of the Graves"]?.x ?? 0, 0.18, accuracy: 0.001)
        XCTAssertEqual(byName["Dragon Soul, Shattered"]?.x ?? 0, 0.37, accuracy: 0.001)
    }

    func testPickSlotsKeepsBestPerPosition() {
        func option(_ name: String, _ x: CGFloat, _ priority: Double) -> PlacedOption {
            PlacedOption(rating: CardRating(card: Card(id: name, name: name, hearthstoneClass: nil), score: 80, tier: .B),
                         x: x, priority: priority)
        }
        let picked = PlacedOption.pickSlots([
            option("Chromie", 0.56, PlacedOption.namePriority),
            option("Wrong", 0.19, 1.8),
            option("Talanji", 0.18, 2.0),
            option("Soul", 0.37, PlacedOption.namePriority),
            option("Chromie", 0.55, 1.9),
        ], count: 3, minGap: 0.1)
        XCTAssertEqual(picked.map(\.rating.card.name), ["Talanji", "Soul", "Chromie"])
    }
}
