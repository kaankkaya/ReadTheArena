import SwiftUI

struct DraftOverlayView: View {
    let ratings: [CardRating]
    /// Synergy chips keyed by card id.
    var synergies: [String: [SynergyHint]] = [:]
    /// Legendary packages keyed by the option's card id.
    var packages: [String: PackageInfo] = [:]
    /// The deck's mana curve; nil hides the chart.
    var curve: ManaCurve?

    /// Highest score among the shown options; display only.
    private var bestScore: Double? { ratings.map(\.score).max() }
    private var columnWidth: CGFloat { packages.isEmpty ? 116 : 140 }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(ratings) { rating in
                VStack(spacing: 6) {
                    RatingBadge(rating: rating, isBest: ratings.count > 1 && rating.score == bestScore)
                    ForEach(synergies[rating.card.id] ?? [], id: \.self) { hint in
                        SynergyChip(hint: hint)
                    }
                    if let package = packages[rating.card.id] {
                        PackageView(package: package)
                    }
                }
                .frame(width: columnWidth)
            }
            if let curve, curve.total > 0 {
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 1)
                    .padding(.vertical, 4)
                ManaCurveView(curve: curve)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .overlayPanel()
    }
}

private struct RatingBadge: View {
    let rating: CardRating
    let isBest: Bool

    private var color: Color { OverlayStyle.tierColor(rating.tier) }

    var body: some View {
        VStack(spacing: 2) {
            Text(rating.tier.rawValue)
                .font(.system(size: 30, weight: .black, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [color, color.opacity(0.7)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: color.opacity(0.5), radius: 6)
            Text(rating.scoreLabel)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.8))
        }
        .frame(width: 72, height: 66)
        .overlayTile(accent: color, highlighted: isBest)
        .overlay(alignment: .top) {
            if isBest {
                OverlayTag(text: "BEST", symbol: "crown.fill", color: OverlayStyle.gold)
                    .background(Color.black.opacity(0.85), in: Capsule())
                    .offset(y: -9)
            }
        }
    }
}

private struct PackageView: View {
    let package: PackageInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 9))
                Text("PACKAGE")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.6)
                Spacer(minLength: 2)
                if let winRate = package.winRate {
                    Text(String(format: "%.1f%%", winRate))
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(winRate >= 50 ? OverlayStyle.positive : OverlayStyle.negative)
                }
            }
            .foregroundStyle(.white.opacity(0.7))

            ForEach(package.cards, id: \.self) { card in
                HStack(spacing: 4) {
                    if let cost = card.cost { ManaGem(cost: cost, size: 14) }
                    Text(card.name)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 2)
                    Text(card.label ?? "–")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(card.tier.map(OverlayStyle.tierColor) ?? .white.opacity(0.5))
                }
            }
        }
        .padding(7)
        .overlayTile()
    }
}

private struct ManaCurveView: View {
    let curve: ManaCurve
    private let barHeight: CGFloat = 54

    private var scale: Double {
        max(Double(curve.counts.max() ?? 0), curve.targets.max() ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "chart.bar.fill").font(.system(size: 9))
                Text("CURVE")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.6)
                Spacer(minLength: 2)
                Text("\(curve.total)")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.7))

            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(ManaCurve.buckets.enumerated()), id: \.offset) { index, bucket in
                    bar(count: curve.counts[index], target: curve.targets[index],
                        highlighted: curve.highlighted.contains(bucket), label: ManaCurve.label(for: bucket))
                }
            }
        }
        .frame(width: 132)
    }

    private func bar(count: Int, target: Double, highlighted: Bool, label: String) -> some View {
        // Same rule as the "Curve ↑" chip: at least one card under the target.
        let short = Double(count) <= target - 1
        let color = highlighted ? OverlayStyle.gold : (short ? OverlayStyle.warning : OverlayStyle.mana)
        return VStack(spacing: 3) {
            Text("\(count)")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(count > 0 ? 0.85 : 0.35))
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.07))
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [color, color.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                    .frame(height: barHeight * CGFloat(Double(count) / scale))
                // Target for the deck's size so far.
                Rectangle()
                    .fill(Color.white.opacity(0.7))
                    .frame(height: 1.5)
                    .offset(y: -barHeight * CGFloat(target / scale))
            }
            .frame(width: 14, height: barHeight)
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(highlighted ? OverlayStyle.gold : .white.opacity(0.6))
        }
    }
}

private struct SynergyChip: View {
    let hint: SynergyHint

    var body: some View {
        OverlayTag(text: hint.label, symbol: symbol, color: color)
    }

    private var symbol: String {
        switch hint.kind {
        case .payoff:  "link"
        case .enabler: "arrow.up.right"
        case .curve:   "chart.bar.fill"
        }
    }

    private var color: Color {
        switch hint.kind {
        case .payoff:  Color(red: 0.78, green: 0.55, blue: 1.0)
        case .enabler: Color(red: 0.45, green: 0.70, blue: 1.0)
        case .curve:   Color(red: 0.35, green: 0.85, blue: 0.80)
        }
    }
}

#Preview {
    DraftOverlayView(ratings: [
        CardRating(card: Card(id: "1", name: "Fireball", hearthstoneClass: "Mage"), score: 88, tier: .B),
        CardRating(card: Card(id: "2", name: "Sheep", hearthstoneClass: "Mage"), score: 62, tier: .D),
        CardRating(card: Card(id: "3", name: "Pyroblast", hearthstoneClass: "Mage"), score: 104, tier: .S),
    ], synergies: [
        "1": [SynergyHint(kind: .payoff(count: 3), topic: "Dragon"), SynergyHint(kind: .curve, topic: "")],
        "3": [SynergyHint(kind: .enabler(count: 2), topic: "Fire")],
    ])
    .padding(30)
}
