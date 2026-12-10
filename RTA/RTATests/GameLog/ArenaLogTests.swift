import XCTest
@testable import RTA

final class ArenaLogParserTests: XCTestCase {
    private func parse(_ lines: [String]) -> ArenaDraftState {
        var state = ArenaDraftState()
        lines.forEach { ArenaLogParser.apply($0, to: &state) }
        return state
    }

    func testFreshDraftTracksHeroAndPicks() {
        let state = parse([
            "D 02:53:10.1 DraftManager.OnBegin - Got new draft deck with ID: 42",
            "D 02:53:10.2 SetDraftMode - DRAFTING",
            "D 02:53:20.0 Client chooses: Crystalforge Uther (HERO_04al_Uther)",
            "D 02:53:21.0 DraftManager.OnChosen(): hero=HERO_04al_Uther",
            "D 02:53:40.0 Client chooses: Runi, Temporal Guardian (TIME_EVENT_1)",
            "D 02:53:50.0 Client chooses: Amitut, Keeper of Amitus (BE_143)",
        ])
        XCTAssertEqual(state.deckID, "42")
        XCTAssertTrue(state.isDrafting)
        XCTAssertEqual(state.heroCardID, "HERO_04al_Uther")
        XCTAssertEqual(state.heroName, "Crystalforge Uther")
        XCTAssertEqual(state.cards, [
            DraftedCard(cardID: "TIME_EVENT_1", name: "Runi, Temporal Guardian"),
            DraftedCard(cardID: "BE_143", name: "Amitut, Keeper of Amitus"),
        ])
    }

    func testDeckSnapshotReplacesCards() {
        let state = parse([
            "D 02:01:28.0 DraftManager.OnChoicesAndContents - Draft Deck ID: 7, Hero Card = HERO_05ad",
            "D 02:01:28.0 DraftManager.OnChoicesAndContents - Draft deck contains card BE_732",
            "D 02:01:28.0 DraftManager.OnChoicesAndContents - Draft Deck ID: 7, Hero Card = HERO_05ad",
            "D 02:01:28.0 DraftManager.OnChoicesAndContents - Draft deck contains card BE_732",
            "D 02:01:28.0 DraftManager.OnChoicesAndContents - Draft deck contains card WW_809",
            "D 02:01:28.0 SetDraftMode - ACTIVE_DRAFT_DECK",
        ])
        XCTAssertEqual(state.cards.map(\.cardID), ["BE_732", "WW_809"])
        XCTAssertEqual(state.heroCardID, "HERO_05ad")
        XCTAssertTrue(state.hasActiveDraft)
        XCTAssertFalse(state.isDrafting)
    }

    func testParseChoiceHandlesParenthesesInName() {
        let choice = ArenaLogParser.parseChoice("Card (Name) Here (ABC_123)")
        XCTAssertEqual(choice?.name, "Card (Name) Here")
        XCTAssertEqual(choice?.cardID, "ABC_123")
    }
}

final class ArenaLogWatcherTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ text: String, session: String, append: Bool = false) throws {
        let dir = root.appendingPathComponent(session, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("Arena.log")
        if append, let handle = try? FileHandle(forWritingTo: file) {
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(text.utf8))
            try handle.close()
        } else {
            try Data(text.utf8).write(to: file)
        }
    }

    func testReturnsNilWithoutLogs() async {
        let state = await ArenaLogWatcher(logsRoot: root).poll()
        XCTAssertNil(state)
    }

    func testReadsAppendedLinesAndKeepsPartialLine() async throws {
        let watcher = ArenaLogWatcher(logsRoot: root)
        try write("D 1 DraftManager.OnBegin - Got new draft deck with ID: 1\nD 2 Client chooses: Loot Hoarder (CORE_EX1_096)\nD 3 Client chooses: Tank Reg",
                  session: "Hearthstone_2026_12_10_01_00_00")
        var state = await watcher.poll()
        XCTAssertEqual(state?.cards.count, 1)

        try write("iment (BE_550)\n", session: "Hearthstone_2026_12_10_01_00_00", append: true)
        state = await watcher.poll()
        XCTAssertEqual(state?.cards.last, DraftedCard(cardID: "BE_550", name: "Tank Regiment"))
    }

    func testSwitchesToNewestSession() async throws {
        let watcher = ArenaLogWatcher(logsRoot: root)
        try write("D 1 DraftManager.OnBegin - Got new draft deck with ID: 1\n", session: "Hearthstone_2026_12_09_01_00_00")
        _ = await watcher.poll()
        try write("D 1 DraftManager.OnBegin - Got new draft deck with ID: 2\n", session: "Hearthstone_2026_12_10_01_00_00")
        let state = await watcher.poll()
        XCTAssertEqual(state?.deckID, "2")
    }
}

final class SceneLogWatcherTests: XCTestCase {
    func testParseSceneLoaded() {
        XCTAssertEqual(SceneLogWatcher.parseSceneLoaded(
            "D 02:01:30.64 LoadingScreen.OnSceneLoaded() - prevMode=HUB currMode=DRAFT"), "DRAFT")
        XCTAssertNil(SceneLogWatcher.parseSceneLoaded(
            "D 02:01:26.45 LoadingScreen.OnScenePreUnload() - prevMode=HUB nextMode=DRAFT m_phase=INVALID"))
        XCTAssertNil(SceneLogWatcher.parseSceneLoaded("D 1 Gameplay.OnPowerHistory() - powerList=3"))
    }

    func testPollTracksLatestScene() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let dir = root.appendingPathComponent("Hearthstone_2026_12_10_01_00_00", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("""
        D 1 LoadingScreen.OnSceneLoaded() - prevMode=STARTUP currMode=HUB
        D 2 LoadingScreen.OnSceneLoaded() - prevMode=HUB currMode=DRAFT

        """.utf8).write(to: dir.appendingPathComponent("LoadingScreen.log"))

        let scene = await SceneLogWatcher(logsRoot: root).poll()
        XCTAssertEqual(scene, "DRAFT")
    }
}

final class GameLogSnapshotTests: XCTestCase {
    func testChoosingRequiresDraftSceneAndDraftingMode() {
        let drafting = ArenaDraftState(deckID: "1", mode: "DRAFTING")
        XCTAssertTrue(GameLogSnapshot(scene: "DRAFT", draft: drafting).isChoosing)
        XCTAssertFalse(GameLogSnapshot(scene: "GAMEPLAY", draft: drafting).isChoosing)
        XCTAssertFalse(GameLogSnapshot(scene: "DRAFT",
                                       draft: ArenaDraftState(deckID: "1", mode: "ACTIVE_DRAFT_DECK")).isChoosing)
    }

    func testChoiceKeyChangesOnPick() {
        var draft = ArenaDraftState(deckID: "1", heroCardID: "HERO_04", mode: "DRAFTING")
        let before = GameLogSnapshot(scene: "DRAFT", draft: draft).choiceKey
        draft.cards.append(DraftedCard(cardID: "BE_143", name: "Amitut, Keeper of Amitus"))
        XCTAssertNotEqual(before, GameLogSnapshot(scene: "DRAFT", draft: draft).choiceKey)
    }

    func testUnavailableWithoutLogs() {
        XCTAssertFalse(GameLogSnapshot(scene: nil, draft: nil).isAvailable)
    }
}

final class RedraftLogTests: XCTestCase {
    private func parse(_ lines: [String]) -> ArenaDraftState {
        var state = ArenaDraftState()
        lines.forEach { ArenaLogParser.apply($0, to: &state) }
        return state
    }

    /// Real sequence from a redraft: snapshot, picks, then ACTIVE while the discard screen shows.
    private let redraft = [
        "D 05:24:40.6 SetDraftMode - REDRAFTING",
        "D 05:24:47.2 DraftManager.OnRedraftBegin - Got new redraft deck with ID: 63",
        "D 05:24:47.3 DraftManager.OnChoicesAndContents - Draft Deck ID: 62, Hero Card = HERO_04al_Uther",
        "D 05:24:47.3 DraftManager.OnChoicesAndContents - Draft deck contains card BE_229",
        "D 05:24:47.3 DraftManager.OnChoicesAndContents - Draft deck contains card WW_342",
        "D 05:25:13.6 Client chooses: Neon Innovation (TIME_016)",
        "D 05:25:52.3 Client chooses: Angry Helhound (TTN_713)",
        "D 05:26:20.1 SetDraftMode - ACTIVE_DRAFT_DECK",
    ]

    func testRedraftPicksAwaitDiscard() {
        let state = parse(redraft)
        XCTAssertTrue(state.awaitsDiscard)
        XCTAssertEqual(state.redraftPicks.map(\.cardID), ["TIME_016", "TTN_713"])
        XCTAssertEqual(state.preRedraftCards.map(\.cardID), ["BE_229", "WW_342"])
    }

    func testNotAwaitingDiscardWhilePicking() {
        XCTAssertFalse(parse(Array(redraft.dropLast())).awaitsDiscard)
    }

    func testSnapshotAfterPicksEndsRedraft() {
        let state = parse(redraft + [
            "D 06:00:00.0 DraftManager.OnChoicesAndContents - Draft Deck ID: 62, Hero Card = HERO_04al_Uther",
            "D 06:00:00.0 DraftManager.OnChoicesAndContents - Draft deck contains card TIME_016",
        ])
        XCTAssertFalse(state.awaitsDiscard)
        XCTAssertTrue(state.redraftPicks.isEmpty)
    }

    func testRunEndClearsRedraft() {
        XCTAssertFalse(parse(redraft + ["D 06:00:00.0 SetDraftMode - IN_REWARDS"]).inRedraft)
    }

    func testSnapshotDiscardFlags() {
        let draft = parse(redraft)
        XCTAssertTrue(GameLogSnapshot(scene: "DRAFT", draft: draft).mayBeDiscarding)
        XCTAssertFalse(GameLogSnapshot(scene: "GAMEPLAY", draft: draft).mayBeDiscarding)
    }

    @MainActor
    func testDiscardPromptDetection() {
        XCTAssertTrue(DraftCoordinator.isDiscardPrompt(["Edit Your Deck", "Discard 5 cards from your deck:"]))
        XCTAssertTrue(DraftCoordinator.isDiscardPrompt(["Discard 1 card from your deck:"]))
        XCTAssertFalse(DraftCoordinator.isDiscardPrompt(["Choose a card for your deck:", "Discard"]))
    }
}
