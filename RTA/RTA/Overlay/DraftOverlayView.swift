import SwiftUI

struct DraftOverlayView: View {
    let ratings: [CardRating]

    var body: some View {
        HStack(spacing: 16) {
            ForEach(ratings) { rating in
                RatingBadge(rating: rating)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct RatingBadge: View {
    let rating: CardRating

    var body: some View {
        VStack(spacing: 4) {
            Text(rating.tier.rawValue)
                .font(.system(size: 28, weight: .black))
                .foregroundStyle(tierColor)
            Text(String(format: "%.0f", rating.score))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(width: 60, height: 60)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
    }

    private var tierColor: Color {
        switch rating.tier {
        case .S: .yellow
        case .A: .green
        case .B: .mint
        case .C: .orange
        case .D: .red
        case .F: .gray
        }
    }
}

#Preview {
    DraftOverlayView(ratings: [
        CardRating(card: Card(id: "1", name: "Fireball", hearthstoneClass: "Mage"), score: 88, tier: .A),
        CardRating(card: Card(id: "2", name: "Sheep", hearthstoneClass: "Mage"), score: 42, tier: .C),
        CardRating(card: Card(id: "3", name: "Pyroblast", hearthstoneClass: "Mage"), score: 95, tier: .S),
    ])
    .padding()
}
