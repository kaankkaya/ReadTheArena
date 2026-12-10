import XCTest
@testable import RTA

final class DeckLogTests: XCTestCase {
    /// Real deck code from Decks.log ("Finished Editing Deck", 30 cards, 4 duplicates).
    private let code = "AAEBAdfJBhbz9gOcnwSt9QWWjgb4lQa0nga1ngbTngazoQaGowbOsAbBvwbewQab8gacqQe4sgfLtgfMtgfq3QfR/QeF/genkggE658Eho8G1+kH3oEIAAA="

    func testDeckstringDecodesCountsWithDuplicates() throws {
        let entries = try XCTUnwrap(Deckstring.decode(code))
        XCTAssertEqual(entries.count, 26)
        XCTAssertEqual(entries.map(\.count).reduce(0, +), 30)
        XCTAssertEqual(entries.filter { $0.count == 2 }.count, 4)
    }

    func testDeckstringRejectsGarbage() {
        XCTAssertNil(Deckstring.decode("not base64!"))
    }

    private func parse(_ lines: [String]) -> DeckLogState {
        var state = DeckLogState()
        lines.forEach { state.apply($0) }
        return state
    }

    func testParsesFinishedEditingAndGameStart() throws {
        let state = parse([
            "I 05:34:47.3238440 Starting Arena Game With Deck:",
            "I 05:34:47.3238440 ### ",
            "I 05:34:47.3238440 # Deck ID: 62",
            "I 05:34:47.3238440 AAEBAold",
            "W 05:53:34.3172200 Your deck doesn't care about Validity.",
            "I 05:53:35.3660670 Finished Editing Deck:",
            "I 05:53:35.3660670 ### ",
            "I 05:53:35.3660670 # Deck ID: 62",
            "I 05:53:35.3660670 AAEBAnew",
        ])
        let deck = try XCTUnwrap(state.decks["62"])
        XCTAssertEqual(deck.deckstring, "AAEBAnew")
        XCTAssertEqual(deck.kind, .finishedEditing)
        XCTAssertEqual(deck.time, 5 * 3600 + 53 * 60 + 35.366067, accuracy: 0.001)
    }

    func testIgnoresCollectionDecks() {
        let state = parse([
            "I 23:42:59.3254510 Deck Contents Received:",
            "I 23:42:59.3254510 ### Control Warrior",
            "I 23:42:59.3254510 # Deck ID: 99",
            "I 23:42:59.3254510 AAECAfm1Bw",
        ])
        XCTAssertTrue(state.decks.isEmpty)
    }

    // MARK: - Snapshot

    private func redraftState() -> ArenaDraftState {
        var state = ArenaDraftState()
        [
            "D 05:47:49.2 SetDraftMode - REDRAFTING",
            "D 05:47:55.3 DraftManager.OnRedraftBegin - Got new redraft deck with ID: 63",
            "D 05:47:55.4 DraftManager.OnChoicesAndContents - Draft Deck ID: 62, Hero Card = HERO_04al_Uther",
            "D 05:47:55.4 DraftManager.OnChoicesAndContents - Draft deck contains card BE_229",
            "D 05:49:44.2 Client chooses: Vaultkeeper (BE_151)",
            "D 05:49:44.4 SetDraftMode - ACTIVE_DRAFT_DECK",
        ].forEach { ArenaLogParser.apply($0, to: &state) }
        return state
    }

    private func decks(_ kind: LoggedDeck.Kind, at time: String, code: String) -> DeckLogState {
        parse(["I \(time) \(kind == .finishedEditing ? "Finished Editing Deck:" : "Starting Arena Game With Deck:")",
               "I \(time) # Deck ID: 62", "I \(time) \(code)"])
    }

    func testGameStartDeckBeforeRedraftIsPreRedraftDeck() {
        let snapshot = GameLogSnapshot(scene: "DRAFT", draft: redraftState(),
                                       decks: decks(.startingGame, at: "05:34:47.3", code: "AAEBAold"))
        XCTAssertEqual(snapshot.preRedraftDeckstring, "AAEBAold")
        XCTAssertNil(snapshot.currentDeckstring, "older than the redraft picks")
        XCTAssertTrue(snapshot.mayBeDiscarding)
    }

    func testFinishedEditingEndsDiscardAndBecomesCurrentDeck() {
        let snapshot = GameLogSnapshot(scene: "DRAFT", draft: redraftState(),
                                       decks: decks(.finishedEditing, at: "05:53:35.3", code: "AAEBAnew"))
        XCTAssertTrue(snapshot.discardFinished)
        XCTAssertFalse(snapshot.mayBeDiscarding)
        XCTAssertEqual(snapshot.currentDeckstring, "AAEBAnew")
    }
}
