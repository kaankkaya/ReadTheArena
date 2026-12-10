import Foundation

/// Arena performance of a single class.
nonisolated struct HeroStats: Codable, Sendable, Equatable, Identifiable {
    var id: Int { heroClass.rawValue }
    let heroClass: HeroClass
    /// Percentage, 0–100.
    let winRate: Double
    /// Percentage of drafts where the class was picked when offered, 0–100.
    let pickRate: Double
    let numDrafts: Int
}
