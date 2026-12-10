import SwiftUI

/// Redraft discard screen: which deck card to discard for each new pick.
struct SwapOverlayView: View {
    let suggestions: [SwapSuggestion]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Swap suggestions")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
            ForEach(suggestions) { suggestion in
                SwapRow(suggestion: suggestion)
            }
        }
        .padding(10)
        .frame(width: 230, alignment: .leading)
        .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct SwapRow: View {
    let suggestion: SwapSuggestion

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text("+").foregroundStyle(.green)
                CardLabel(card: suggestion.incoming)
                Spacer(minLength: 4)
                if let delta = suggestion.scoreDelta {
                    Text(String(format: "%+.0f", delta))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(delta >= 0 ? .green : .orange)
                }
            }
            HStack(spacing: 4) {
                Text("−").foregroundStyle(.red)
                CardLabel(card: suggestion.outgoing)
            }
            HStack(spacing: 4) {
                ForEach(suggestion.reasons, id: \.self) { reason in
                    Text(reason)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .foregroundStyle(.white)
                        .background(Color.red.opacity(0.45), in: Capsule())
                }
            }
            .padding(.leading, 14)
        }
        .font(.system(size: 12, weight: .semibold))
    }
}

private struct CardLabel: View {
    let card: SwapCard

    var body: some View {
        HStack(spacing: 4) {
            if let cost = card.cost {
                Text("\(cost)")
                    .font(.system(size: 10, weight: .black))
                    .frame(width: 16, height: 16)
                    .background(Color.blue.opacity(0.8), in: Circle())
            }
            Text(card.name)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(.white)
    }
}
