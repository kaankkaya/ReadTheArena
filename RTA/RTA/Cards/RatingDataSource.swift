import Foundation

protocol RatingDataSource: Sendable {
    func rating(for cardName: String) async throws -> CardRating?
    func allCards() async throws -> [Card]
}
