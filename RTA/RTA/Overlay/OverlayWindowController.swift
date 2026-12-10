import AppKit
import SwiftUI
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "OverlayWindowController")

@MainActor
final class OverlayWindowController {
    private var panel: NSPanel?

    private let overlayWidth:  CGFloat = 640
    private let overlayHeight: CGFloat = 100
    /// Keeps the overlay below the Hearthstone title bar and "Draft Your Deck" banner.
    private let titleBarInset: CGFloat = 28
    private let edgeInset: CGFloat = 8

    /// True while the panel is on screen.
    var isVisible: Bool { panel?.isVisible ?? false }

    /// `orderFront: false` only replaces the content, e.g. while the overlay is hidden for focus.
    func show(ratings: [CardRating], decorations: DraftDecorations = DraftDecorations(), windowFrame: CGRect?,
              orderFront: Bool = true) {
        present(DraftOverlayView(ratings: ratings, synergies: decorations.synergies,
                                 packages: decorations.packages, curve: decorations.curve),
                windowFrame: windowFrame, orderFront: orderFront)
    }

    /// Shows class win/pick rates on the hero selection screen.
    func show(heroStats: [HeroStats], windowFrame: CGRect?) {
        present(HeroOverlayView(stats: heroStats), windowFrame: windowFrame)
    }

    /// Shows redraft swap suggestions at the right edge of the game window.
    func show(swaps: [SwapSuggestion], windowFrame: CGRect?, orderFront: Bool = true) {
        present(SwapOverlayView(suggestions: swaps), windowFrame: windowFrame, alignment: .trailing,
                orderFront: orderFront)
    }

    private enum Alignment { case topCenter, trailing }

    private func present(_ view: some View, windowFrame: CGRect?, alignment: Alignment = .topCenter,
                         orderFront: Bool = true) {
        if panel == nil { panel = makePanel() }
        panel?.contentView = NSHostingView(rootView: view)
        position(relativeTo: windowFrame, alignment: alignment)
        if orderFront { panel?.orderFrontRegardless() }
    }

    func hide() {
        panel?.orderOut(nil)
    }

    /// Shows the last presented content again without rebuilding it.
    func reveal() {
        guard let panel, panel.contentView != nil else { return }
        panel.orderFrontRegardless()
    }

    // MARK: - Private

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: overlayWidth, height: overlayHeight),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }

    private func position(relativeTo windowFrame: CGRect?, alignment: Alignment) {
        guard let panel else { return }
        let size = panel.contentView?.fittingSize ?? CGSize(width: overlayWidth, height: overlayHeight)
        panel.setContentSize(size)

        // SCWindow frames use a top-left origin on the primary display; AppKit uses bottom-left.
        if let windowFrame, let primary = NSScreen.screens.first {
            let appKitMaxY = primary.frame.maxY - windowFrame.minY
            let origin: CGPoint
            switch alignment {
            case .topCenter:
                origin = CGPoint(x: windowFrame.midX - size.width / 2,
                                 y: appKitMaxY - titleBarInset - size.height)
            case .trailing:
                // Vertically centered against the window's right edge.
                let appKitMidY = appKitMaxY - windowFrame.height / 2
                origin = CGPoint(x: windowFrame.maxX - size.width - edgeInset,
                                 y: appKitMidY - size.height / 2)
            }
            log.debug("Overlay origin: \(origin.x), \(origin.y) for window \(String(describing: windowFrame))")
            panel.setFrameOrigin(origin)
            return
        }

        guard let screen = NSScreen.main else { panel.center(); return }
        panel.setFrameOrigin(CGPoint(x: screen.frame.midX - size.width / 2,
                                     y: screen.frame.maxY - 53 - size.height))
    }
}
