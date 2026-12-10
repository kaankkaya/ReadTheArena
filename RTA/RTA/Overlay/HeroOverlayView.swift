import SwiftUI

/// Win/pick rate badges for the classes offered on the hero selection screen.
struct HeroOverlayView: View {
    let stats: [HeroStats]

    /// Highest win rate among the shown classes; display only.
    private var bestWinRate: Double? { stats.map(\.winRate).max() }

    var body: some View {
        HStack(spacing: 12) {
            ForEach(stats) { stat in
                HeroBadge(stats: stat, isBest: stats.count > 1 && stat.winRate == bestWinRate)
            }
        }
        .padding(12)
        .overlayPanel()
    }
}

private struct HeroBadge: View {
    let stats: HeroStats
    let isBest: Bool

    /// Arena class win rates sit roughly between 40% and 60%; the bar maps that range.
    private var barFraction: CGFloat {
        CGFloat(min(max((stats.winRate - 40) / 20, 0.04), 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(stats.heroClass.displayName.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isBest {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(OverlayStyle.gold)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.1f", stats.winRate))
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(winRateColor)
                Text("% WR")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(winRateColor.opacity(0.8))
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(LinearGradient(colors: [winRateColor.opacity(0.6), winRateColor],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * barFraction)
                }
            }
            .frame(height: 4)

            Label(String(format: "Pick %.1f%%", stats.pickRate), systemImage: "hand.point.up.left.fill")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
                .labelStyle(.titleAndIcon)
        }
        .padding(10)
        .frame(width: 150)
        .overlayTile(accent: winRateColor, highlighted: isBest)
    }

    private var winRateColor: Color {
        switch stats.winRate {
        case 52...:   OverlayStyle.positive
        case 50..<52: Color(red: 0.35, green: 0.85, blue: 0.85)
        case 48..<50: OverlayStyle.warning
        default:      OverlayStyle.negative
        }
    }
}

#Preview {
    HeroOverlayView(stats: [
        HeroStats(heroClass: .deathKnight, winRate: 53.49, pickRate: 85.09, numDrafts: 1306),
        HeroStats(heroClass: .mage,        winRate: 44.72, pickRate: 29.83, numDrafts: 449),
        HeroStats(heroClass: .paladin,     winRate: 51.27, pickRate: 37.8,  numDrafts: 512),
    ])
    .padding(30)
}
