import SwiftUI

struct DraftOverlayView: View {
    let ratings: [CardRating]
    /// Synergy chips keyed by card id.
    var synergies: [String: [SynergyHint]] = [:]

    /// Highest score among the shown options; display only.
    private var bestScore: Double? { ratings.map(\.score).max() }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(ratings) { rating in
                VStack(spacing: 6) {
                    RatingBadge(rating: rating, isBest: ratings.count > 1 && rating.score == bestScore)
                    ForEach(synergies[rating.card.id] ?? [], id: \.self) { hint in
                        SynergyChip(hint: hint)
                    }
                }
                .frame(width: 116)
            }
        }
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
