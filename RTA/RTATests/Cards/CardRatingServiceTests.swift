import XCTest
@testable import RTA

final class CardRatingServiceTests: XCTestCase {
    func testRatingsForKnownCard() async throws {
        let service = CardRatingService(dataSource: StubDataSource())
        let ratings = try await service.ratings(for: ["Fireball"])
        XCTAssertEqual(ratings.count, 1)
        XCTAssertEqual(ratings[0].card.name, "Fireball")
        XCTAssertEqual(ratings[0].tier, .A)
    }

    func testRatingsForUnknownCardReturnsEmpty() async throws {
        let service = CardRatingService(dataSource: StubDataSource())
        let ratings = try await service.ratings(for: ["UnknownCard99999"])
        XCTAssertTrue(ratings.isEmpty)
    }

    func testFuzzyMatchIgnoresPunctuation() async throws {
        let service = CardRatingService(dataSource: StubDataSource())
        let ratings = try await service.ratings(for: ["Amrat Keeper of Amitus"])
        XCTAssertEqual(ratings.first?.card.name, "Amitut, Keeper of Amitus")
    }

    func testRatingsUseHeroClassScore() async throws {
        let service = CardRatingService(dataSource: StubDataSource())
        let ratings = try await service.ratings(for: ["Fireball"], heroClass: .warlock)
        XCTAssertEqual(ratings.first?.score, 50)
    }

    func testRatingsForCardIDs() async throws {
        let service = CardRatingService(dataSource: StubDataSource())
        let ratings = try await service.ratings(forCardIDs: ["BE_143", "UNKNOWN_1"])
        XCTAssertEqual(ratings.map(\.card.name), ["Amitut, Keeper of Amitus"])
    }

    func testRatingsForMultipleCards() async throws {
        let service = CardRatingService(dataSource: StubDataSource())
        let ratings = try await service.ratings(for: ["Fireball", "Pyroblast"])
        XCTAssertEqual(ratings.count, 2)
    }
}

private struct StubDataSource: RatingDataSource {
    func refresh() async throws {}
    private let db: [String: CardRating] = [
        "Fireball":  CardRating(card: Card(id: "CS2_029", name: "Fireball",  hearthstoneClass: "Mage"), score: 85, tier: .A),
        "Pyroblast": CardRating(card: Card(id: "CS2_031", name: "Pyroblast", hearthstoneClass: "Mage"), score: 95, tier: .S),
        "Amitut, Keeper of Amitus": CardRating(card: Card(id: "BE_143", name: "Amitut, Keeper of Amitus", hearthstoneClass: "Paladin"), score: 68, tier: .D),
    ]

    func rating(for cardName: String, heroClass: HeroClass?) async throws -> CardRating? {
        if heroClass == .warlock, cardName == "Fireball" {
            return CardRating(card: Card(id: "CS2_029", name: "Fireball", hearthstoneClass: "Mage"), score: 50, tier: .F)
        }
        return db[cardName]
    }
    func allCards() async throws -> [Card] { db.values.map(\.card) }
    func rating(forCardID cardID: String, heroClass: HeroClass?) async throws -> CardRating? {
        db.values.first { $0.card.id == cardID }
    }
}
