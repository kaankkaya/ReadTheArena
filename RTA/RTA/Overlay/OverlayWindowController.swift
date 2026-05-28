import AppKit
import SwiftUI
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "OverlayWindowController")

@MainActor
final class OverlayWindowController {
    private var panel: NSPanel?

    private let overlayWidth:  CGFloat = 640
    private let overlayHeight: CGFloat = 100

    func show(ratings: [CardRating], windowFrame: CGRect?) {
        if panel == nil { panel = makePanel() }
        panel?.contentView = NSHostingView(rootView: DraftOverlayView(ratings: ratings))
        position(relativeTo: windowFrame)
        panel?.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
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

    private func position(relativeTo windowFrame: CGRect?) {
        guard let panel else { return }

        let screen = NSScreen.main
        log.debug("SCKit windowFrame: \(String(describing: windowFrame))")
        log.debug("NSScreen.main frame: \(String(describing: screen?.frame))")

        guard let screen = screen else { panel.center(); return }
        let screenFrame = screen.frame

        // Top-center of the screen, just below the macOS menu bar (~25pt) and HS title bar (~28pt)
        let origin = CGPoint(
            x: screenFrame.midX - overlayWidth / 2,
            y: screenFrame.maxY - 53 - overlayHeight
        )
        log.debug("Overlay origin: \(origin.x), \(origin.y)")
        panel.setFrameOrigin(origin)
    }
}
