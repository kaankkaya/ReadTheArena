import Foundation

struct CardRating: Identifiable, Sendable {
    var id: String { card.id }
    let card: Card
    let score: Double
    let tier: Tier

    enum Tier: String, CaseIterable, Sendable {
        case S, A, B, C, D, F
    }
}
