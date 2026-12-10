import SwiftUI

/// Redraft discard screen: which deck card to discard for each new pick.
struct SwapOverlayView: View {
    let suggestions: [SwapSuggestion]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.left.arrow.right.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(OverlayStyle.gold)
                Text("Swap Suggestions")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(suggestions.count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.1), in: Capsule())
            }

            ForEach(suggestions) { suggestion in
                SwapRow(suggestion: suggestion)
            }
        }
        .padding(12)
        .frame(width: 250, alignment: .leading)
        .overlayPanel()
    }
}

private struct SwapRow: View {
    let suggestion: SwapSuggestion

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                CardLine(card: suggestion.incoming, symbol: "plus", color: OverlayStyle.positive)
                Spacer(minLength: 4)
                if let delta = suggestion.scoreDelta {
                    Text(String(format: "%+.0f", delta))
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(delta >= 0 ? OverlayStyle.positive : OverlayStyle.warning)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((delta >= 0 ? OverlayStyle.positive : OverlayStyle.warning).opacity(0.15),
                                    in: Capsule())
                }
            }
            CardLine(card: suggestion.outgoing, symbol: "minus", color: OverlayStyle.negative)
                .opacity(0.85)
            HStack(spacing: 4) {
                ForEach(suggestion.reasons, id: \.self) { reason in
                    OverlayTag(text: reason, color: .white.opacity(0.75))
                }
            }
            .padding(.leading, 22)
        }
        .padding(8)
        .overlayTile()
    }
}

private struct CardLine: View {
    let card: SwapCard
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .black))
                .foregroundStyle(color)
                .frame(width: 14, height: 14)
                .background(color.opacity(0.18), in: Circle())
            if let cost = card.cost {
                ManaGem(cost: cost)
            }
            Text(card.name)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
