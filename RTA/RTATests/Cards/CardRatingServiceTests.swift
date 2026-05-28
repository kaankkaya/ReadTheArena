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

    func testRatingsForMultipleCards() async throws {
        let service = CardRatingService(dataSource: StubDataSource())
        let ratings = try await service.ratings(for: ["Fireball", "Pyroblast"])
        XCTAssertEqual(ratings.count, 2)
    }
}

private struct StubDataSource: RatingDataSource {
    private let db: [String: CardRating] = [
        "Fireball":  CardRating(card: Card(id: "CS2_029", name: "Fireball",  hearthstoneClass: "Mage"), score: 85, tier: .A),
        "Pyroblast": CardRating(card: Card(id: "CS2_031", name: "Pyroblast", hearthstoneClass: "Mage"), score: 95, tier: .S),
    ]

    func rating(for cardName: String) async throws -> CardRating? { db[cardName] }
    func allCards() async throws -> [Card] { db.values.map(\.card) }
}
