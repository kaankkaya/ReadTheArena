import XCTest
@testable import RTA

final class HSReplayRatingTests: XCTestCase {
    private let json = Data("""
    {"data":{"PALADIN":[
        {"card_id":"TIME_EVENT_999","popularity":17.4,"win_rate":55.5,"num_games":2713},
        {"card_id":"SW_317","popularity":2.8,"win_rate":47.0,"num_games":347,"package_only":true},
        {"card_id":"MID","win_rate":53.0,"num_games":1000},
        {"card_id":"TINY","win_rate":100.0,"num_games":3}],
     "ALL":[{"card_id":"MID","win_rate":52.0,"num_games":5000}]},
     "selected_params":[],"metadata":{"meta_period_id":19}}
    """.utf8)

    private func meta(_ id: String, _ name: String) -> CardMetadata {
        CardMetadata(id: id, name: name, cost: 1, type: "MINION", races: [], spellSchool: nil, mechanics: [], text: "")
    }

    func testBuildsPointsFromWinRates() throws {
        let stats = try HSReplayCardStatsFetcher.parse(json)
        let index = CardMetadataIndex([meta("TIME_EVENT_999", "Sands of Time"), meta("SW_317", "Catacomb Guard"),
                                       meta("MID", "Middle"), meta("TINY", "Tiny")])
        let built = HSReplayRatingDataSource.build(stats, index: index)
        let paladin = try XCTUnwrap(built.byID["PALADIN"])

        XCTAssertNil(paladin["TINY"], "too few games")
        let sands = try XCTUnwrap(paladin["TIME_EVENT_999"])
        let guardCard = try XCTUnwrap(paladin["SW_317"])
        let mid = try XCTUnwrap(paladin["MID"])
        XCTAssertGreaterThan(sands.score, mid.score)
        XCTAssertLessThan(guardCard.score, mid.score)
        XCTAssertEqual(sands.winRate, 55.5)
        XCTAssertEqual(sands.scoreLabel, "55.5%")
        XCTAssertEqual(built.byName["PALADIN"]?["Catacomb Guard"]?.card.id, "SW_317")
    }

    func testClassKeys() {
        XCTAssertEqual(HSReplayCardStatsFetcher.classKey(for: .deathKnight), "DEATHKNIGHT")
        XCTAssertEqual(HSReplayCardStatsFetcher.classKey(for: .demonHunter), "DEMONHUNTER")
        XCTAssertEqual(HSReplayCardStatsFetcher.classKey(for: nil), "ALL")
    }
}
