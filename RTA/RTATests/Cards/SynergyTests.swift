import XCTest
@testable import RTA

private func card(_ id: String, cost: Int? = 3, type: String = "MINION", races: [String] = [],
                  school: String? = nil, mechanics: [String] = [], text: String = "") -> CardMetadata {
    CardMetadata(id: id, name: id, cost: cost, type: type, races: races, spellSchool: school,
                 mechanics: mechanics, text: text)
}

final class SynergyRuleTests: XCTestCase {
    func testPayoffCountsDeckCardsOfTribe() {
        let option = card("DISCIPLE", cost: 8, races: ["DRAGON"], text: "Repeat for each Dragon you're holding.")
        let deck = [card("A", races: ["DRAGON"]), card("B", races: ["ALL"]), card("C", races: ["BEAST"])]
        let hints = SynergyService.hints(for: option, deck: deck)
        XCTAssertTrue(hints.contains(SynergyHint(kind: .payoff(count: 2), topic: "Dragon")))
    }

    func testEnablerCountsDeckPayoffs() {
        let option = card("SPELL", type: "SPELL", school: "HOLY")
        let deck = [card("COWBOY", text: "Your next Holy spell costs (2) less."), card("X")]
        let hints = SynergyService.hints(for: option, deck: deck)
        XCTAssertEqual(hints.first, SynergyHint(kind: .enabler(count: 1), topic: "Holy"))
    }

    func testNoHintWhenDeckLacksTribe() {
        let option = card("RUSTLER", text: "Draw a Beast. It costs (3) less.")
        XCTAssertTrue(SynergyService.hints(for: option, deck: [card("A", races: ["MURLOC"])]).isEmpty)
    }

    func testDemonHunterIsNotDemonTribe() {
        let option = card("X", text: "Discover a Demon Hunter card.")
        XCTAssertTrue(SynergyService.hints(for: option, deck: [card("A", races: ["DEMON"])]).isEmpty)
    }

    func testSchoolNeedsSpellWord() {
        let option = card("X", text: "Give a minion Holy power.")
        XCTAssertTrue(SynergyService.hints(for: option, deck: [card("A", school: "HOLY")]).isEmpty)
    }

    func testCurveGap() {
        // Ten 4-drops: two-drops are missing (target 7 of 30 → 2.3 at 10 picks).
        let deck = (0..<10).map { card("D\($0)", cost: 4) }
        XCTAssertTrue(SynergyService.fillsCurveGap(card("TWO", cost: 2), deck: deck))
        XCTAssertFalse(SynergyService.fillsCurveGap(card("FOUR", cost: 4), deck: deck))
    }

    func testCurveNeedsMinimumPicks() {
        let deck = [card("A", cost: 4)]
        XCTAssertFalse(SynergyService.fillsCurveGap(card("TWO", cost: 2), deck: deck))
    }

}

final class SynergyWordingTests: XCTestCase {
    private func topic(_ name: String) -> SynergyTopic {
        SynergyService.topics.first { $0.name == name }!
    }

    func testGeneratorIsMemberNotPayoff() {
        let summoner = card("S", text: "Summon two 2/1 Dragons with Rush.")
        XCTAssertTrue(topic("Dragon").isMember(summoner))
        XCTAssertFalse(topic("Dragon").isPayoff(summoner))
    }

    func testRandomSpellsFromYourClassIsNotSpellPayoff() {
        let aeonWizard = card("TIME_002", text: "Rewind Battlecry: Get 2 random spells from your class.")
        XCTAssertFalse(topic("Spell").isPayoff(aeonWizard))
        XCTAssertTrue(topic("Spell").isMember(aeonWizard))
    }

    func testCastRandomSpellIsNotSpellPayoff() {
        let tendril = card("YOG_514", text: "Battlecry: Cast a random 1-Cost spell.")
        XCTAssertFalse(topic("Spell").isPayoff(tendril))
    }

    func testSchoolPayoffIsNotGenericSpellPayoff() {
        let cowboy = card("WW_335", text: "Battlecry: Your next Holy spell costs (2) less.")
        XCTAssertTrue(topic("Holy").isPayoff(cowboy))
        XCTAssertFalse(topic("Spell").isPayoff(cowboy))
    }

    func testOwnDeathrattleIsNotPayoff() {
        let ghoul = card("G", mechanics: ["DEATHRATTLE"], text: "Deathrattle: Summon a 1/1.")
        let payoff = card("P", text: "Battlecry: Trigger a friendly minion's Deathrattle.")
        XCTAssertFalse(topic("Deathrattle").isPayoff(ghoul))
        XCTAssertTrue(topic("Deathrattle").isPayoff(payoff))
        let hints = SynergyService.hints(for: payoff, deck: [ghoul])
        XCTAssertEqual(hints.first, SynergyHint(kind: .payoff(count: 1), topic: "Deathrattle"))
    }

    func testDivineShieldGiverIsMember() {
        let protector = card("EX1_362", text: "Battlecry: Give a friendly minion Divine Shield.")
        let payoff = card("P", text: "Whenever a friendly minion loses Divine Shield, draw a card.")
        XCTAssertTrue(topic("Divine Shield").isMember(protector))
        XCTAssertFalse(topic("Divine Shield").isPayoff(protector))
        XCTAssertTrue(topic("Divine Shield").isPayoff(payoff))
    }

    func testMagneticRewardsMechs() {
        let hand = card("DEEP_015", races: ["MECHANICAL"], mechanics: ["MAGNETIC", "REBORN"],
                        text: "Magnetic, Reborn Can Magnetize to Mechs or Undead.")
        let hints = SynergyService.hints(for: hand, deck: [card("M", races: ["MECHANICAL"])])
        XCTAssertEqual(hints, [SynergyHint(kind: .payoff(count: 1), topic: "Mech")])
    }

    func testExcavateRewardsOtherExcavate() {
        let buster = card("WW_002", mechanics: ["EXCAVATE"], text: "Rush Battlecry: Excavate a treasure.")
        let shroom = card("DEEP_018", type: "SPELL", mechanics: ["EXCAVATE"],
                          text: "Give a minion Divine Shield. Excavate a treasure.")
        XCTAssertTrue(SynergyService.hints(for: buster, deck: [shroom])
            .contains(SynergyHint(kind: .payoff(count: 1), topic: "Excavate")))
    }

    func testKeywordFollowedByCostsSentenceIsNotPayoff() {
        let hornswog = card("H", mechanics: ["TAUNT"], text: "Taunt Costs (1) less for each Mana Crystal you've Overloaded this game.")
        XCTAssertFalse(topic("Taunt").isPayoff(hornswog))
        XCTAssertTrue(topic("Dragon").isPayoff(card("K", text: "Your Dragons cost (1) less.")))
    }

    func testFreezerIsFreezeMember() {
        XCTAssertTrue(topic("Freeze").isMember(card("UNG_205", text: "Battlecry: Freeze an enemy.")))
        XCTAssertTrue(topic("Freeze").isPayoff(card("I", text: "Freeze a character. If it was already Frozen, deal 4 damage instead.")))
    }

    func testWeaponPayoff() {
        let payoff = card("P", text: "Battlecry: If you have a weapon equipped, gain +2/+2.")
        XCTAssertTrue(topic("Weapon").isPayoff(payoff))
        XCTAssertTrue(topic("Weapon").isMember(card("W", type: "WEAPON")))
    }

    func testStrongestSynergyFirstAndCurveKeepsSlot() {
        let option = card("X", cost: 2, races: ["BEAST"],
                          text: "Battlecry: Give your Dragons and your Mechs +1/+1.")
        let deck = (0..<4).map { card("D\($0)", cost: 5, races: ["DRAGON"]) }
            + [card("M", cost: 5, races: ["MECHANICAL"])]
        let hints = SynergyService.hints(for: option, deck: deck)
        XCTAssertEqual(hints.first, SynergyHint(kind: .payoff(count: 4), topic: "Dragon"))
        XCTAssertEqual(hints.last?.kind, .curve)
        XCTAssertEqual(hints.count, SynergyService.maxHints)
    }
}

final class HearthstoneJSONTests: XCTestCase {
    func testParseKeepsFieldsAndCleansText() throws {
        let json = Data("""
        [{"id":"TIME_EVENT_301","name":"Disciple of Demise","cost":8,"race":"DRAGON","races":["DRAGON"],
          "mechanics":["BATTLECRY"],"text":"[x]<b>Battlecry:</b> Randomly\\ndestroy another minion."},
         {"id":"OLD","name":"Old","cost":1,"race":"BEAST"},
         {"id":"NONAME","cost":1}]
        """.utf8)
        let cards = try HearthstoneJSONFetcher.parse(json)
        XCTAssertEqual(cards.map(\.id), ["TIME_EVENT_301", "OLD"])
        XCTAssertEqual(cards[0].text, "Battlecry: Randomly destroy another minion.")
        XCTAssertEqual(cards[1].races, ["BEAST"])
    }

    func testIndexFallsBackToName() {
        let index = CardMetadataIndex([card("CORE_1")])
        XCTAssertNotNil(index.card(id: "slug-only", name: "core_1"))
        XCTAssertNil(index.card(id: "slug-only"))
    }

    func testCacheAvoidsRefetchAndRefreshForces() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("meta.json")
        let fetcher = CountingFetcher()
        let source = HearthstoneJSONDataSource(fetcher: fetcher, cacheURL: url)
        _ = try await source.metadata()
        _ = try await source.metadata()
        var count = await fetcher.count
        XCTAssertEqual(count, 1)
        try await source.refresh()
        count = await fetcher.count
        XCTAssertEqual(count, 2)

        let reloaded = HearthstoneJSONDataSource(fetcher: fetcher, cacheURL: url)
        let index = try await reloaded.metadata()
        XCTAssertNotNil(index.card(id: "A"))
        count = await fetcher.count
        XCTAssertEqual(count, 2)
    }
}

private actor CountingFetcher: CardMetadataFetcher {
    private(set) var count = 0
    func fetchCards() async throws -> [CardMetadata] {
        count += 1
        return [card("A")]
    }
}
