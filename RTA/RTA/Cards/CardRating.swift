import Foundation

struct CardRating: Identifiable, Sendable {
    var id: String { card.id }
    let card: Card
    let score: Double
    let tier: Tier

    enum Tier: String, CaseIterable, Sendable {
        case S, A, B, C, D, F
        
        nonisolated init(score: Double) {
            switch score {
            case 100...:   self = .S
            case 90..<100: self = .A
            case 80..<90:  self = .B
            case 70..<80:  self = .C
            case 60..<70:  self = .D
            default:       self = .F
            }
        }
    }
}
