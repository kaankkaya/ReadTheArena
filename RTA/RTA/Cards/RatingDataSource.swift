import Foundation

protocol RatingDataSource: Sendable {
    /// Rating by card name; uses the hero class's score when given, else the class-independent score.
    func rating(for cardName: String, heroClass: HeroClass?) async throws -> CardRating?
    /// Every known card, for fuzzy name matching.
    func allCards() async throws -> [Card]
    /// Looks up a rating by game card id (e.g. `BE_143`), class-specific when `heroClass` is given.
    func rating(forCardID cardID: String, heroClass: HeroClass?) async throws -> CardRating?
    /// Fetches fresh ratings regardless of cache age.
    func refresh() async throws
}
