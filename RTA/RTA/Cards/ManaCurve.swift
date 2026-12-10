import Foundation

/// The deck's mana curve against the target Arena curve, in `SynergyService` buckets (1 = 0–1 … 7 = 7+).
nonisolated struct ManaCurve: Sendable, Equatable {
    static let buckets = Array(1...7)

    /// Cards per bucket, index 0 = bucket 1.
    let counts: [Int]
    /// Target curve scaled to the deck's size so far.
    let targets: [Double]
    /// Buckets of the options on screen, for highlighting.
    let highlighted: Set<Int>

    static func make(costs: [Int], optionCosts: [Int] = []) -> ManaCurve {
        let byBucket = SwapAdvisor.bucketCounts(costs)
        let size = Double(costs.count)
        return ManaCurve(
            counts: buckets.map { byBucket[$0] ?? 0 },
            targets: buckets.map { (SynergyService.targetCurve[$0] ?? 0) * size / 30 },
            highlighted: Set(optionCosts.map(SynergyService.curveBucket))
        )
    }

    static func label(for bucket: Int) -> String {
        switch bucket {
        case 1: "≤1"
        case 7: "7+"
        default: "\(bucket)"
        }
    }

    var total: Int { counts.reduce(0, +) }
}

/// Extra information drawn around the draft options: synergy chips, legendary packages, mana curve.
nonisolated struct DraftDecorations: Sendable, Equatable {
    var synergies: [String: [SynergyHint]] = [:]
    var packages: [String: PackageInfo] = [:]
    var curve: ManaCurve?
}
