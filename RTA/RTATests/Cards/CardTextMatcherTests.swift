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

    @MainActor
    func testGroupsLinesIntoColumns() {
        func line(_ text: String, x: CGFloat, y: CGFloat) -> RecognizedText {
            RecognizedText(text: text, boundingBox: CGRect(x: x - 0.05, y: y, width: 0.1, height: 0.02))
        }
        let lines = [line("b1", x: 0.36, y: 0.4), line("a1", x: 0.17, y: 0.4), line("a0", x: 0.19, y: 0.6),
                     line("c1", x: 0.58, y: 0.3)]
        let columns = DraftCoordinator.groupIntoColumns(lines, seeds: [0.18, 0.37, 0.56])
        XCTAssertEqual(columns.map { $0.map(\.text) }, [["a0", "a1"], ["b1"], ["c1"]])
    }
}
