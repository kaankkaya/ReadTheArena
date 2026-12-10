import SwiftUI

/// Win/pick rate badges for the classes offered on the hero selection screen.
struct HeroOverlayView: View {
    let stats: [HeroStats]

    var body: some View {
        HStack(spacing: 16) {
            ForEach(stats) { HeroBadge(stats: $0) }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct HeroBadge: View {
    let stats: HeroStats

    var body: some View {
        VStack(spacing: 2) {
            Text(stats.heroClass.displayName)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(String(format: "%.1f%%", stats.winRate))
                .font(.system(size: 22, weight: .black))
                .foregroundStyle(winRateColor)
            Text(String(format: "Pick %.1f%%", stats.pickRate))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(width: 140, height: 64)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
    }

    private var winRateColor: Color {
        switch stats.winRate {
        case 52...:   .green
        case 50..<52: .mint
        case 48..<50: .orange
        default:      .red
        }
    }
}

#Preview {
    HeroOverlayView(stats: [
        HeroStats(heroClass: .deathKnight, winRate: 53.49, pickRate: 85.09, numDrafts: 1306),
        HeroStats(heroClass: .mage,        winRate: 44.72, pickRate: 29.83, numDrafts: 449),
        HeroStats(heroClass: .paladin,     winRate: 51.27, pickRate: 37.8,  numDrafts: 512),
    ])
    .padding()
}
