import SwiftUI

/// Shared look for every overlay: dark glass panels, soft strokes, consistent accents.
enum OverlayStyle {
    static let panelRadius: CGFloat = 16
    static let tileRadius: CGFloat = 12

    static let positive = Color(red: 0.36, green: 0.86, blue: 0.52)
    static let negative = Color(red: 1.00, green: 0.42, blue: 0.42)
    static let warning  = Color(red: 1.00, green: 0.70, blue: 0.30)
    static let mana     = Color(red: 0.28, green: 0.55, blue: 1.00)
    static let gold     = Color(red: 1.00, green: 0.82, blue: 0.35)

    static func tierColor(_ tier: CardRating.Tier) -> Color {
        switch tier {
        case .S: gold
        case .A: positive
        case .B: Color(red: 0.35, green: 0.85, blue: 0.85)
        case .C: warning
        case .D: negative
        case .F: Color(white: 0.6)
        }
    }
}

/// Dark translucent panel used as the root background of each overlay.
struct OverlayPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: OverlayStyle.panelRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: OverlayStyle.panelRadius, style: .continuous)
                        .fill(LinearGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.75)],
                                             startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: OverlayStyle.panelRadius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
            // Transparent margin so the shadow is not clipped by the panel window.
            .padding(14)
            .environment(\.colorScheme, .dark)
    }
}

/// Inner tile, slightly lighter than the panel.
struct OverlayTile: ViewModifier {
    var accent: Color = .white
    var highlighted = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: OverlayStyle.tileRadius, style: .continuous)
                    .fill(LinearGradient(colors: [accent.opacity(highlighted ? 0.28 : 0.14), Color.white.opacity(0.04)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: OverlayStyle.tileRadius, style: .continuous)
                    .strokeBorder(accent.opacity(highlighted ? 0.85 : 0.25), lineWidth: highlighted ? 1.5 : 1)
            )
            .shadow(color: highlighted ? accent.opacity(0.45) : .clear, radius: 8)
    }
}

/// Small rounded tag with an optional SF Symbol.
struct OverlayTag: View {
    let text: String
    var symbol: String?
    var color: Color = .white

    var body: some View {
        HStack(spacing: 3) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 8, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(color.opacity(0.16), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.75))
    }
}

/// Hearthstone-style mana cost gem.
struct ManaGem: View {
    let cost: Int
    var size: CGFloat = 18

    var body: some View {
        Text("\(cost)")
            .font(.system(size: size * 0.6, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(LinearGradient(colors: [OverlayStyle.mana, OverlayStyle.mana.opacity(0.6)],
                                         startPoint: .top, endPoint: .bottom))
                    .rotationEffect(.degrees(45))
                    .scaleEffect(0.78)
            )
    }
}

extension View {
    func overlayPanel() -> some View { modifier(OverlayPanel()) }
    func overlayTile(accent: Color = .white, highlighted: Bool = false) -> some View {
        modifier(OverlayTile(accent: accent, highlighted: highlighted))
    }
}
