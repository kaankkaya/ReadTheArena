import Foundation
import os.log
import AppKit

private let log = Logger(subsystem: "kaankaya.RTA", category: "DraftCoordinator")

/// Orchestrates the full draft-detection pipeline on the main actor.
/// Heavy work (capture, OCR, rating lookup) runs on background actors via await.
@MainActor
final class DraftCoordinator {
    private let captureService = ScreenCaptureService()
    private let ocrService     = VisionOCRService()
    private let ratingService:   CardRatingService
    private let overlayController: OverlayWindowController

    private var scanTask: Task<Void, Never>?
    private var shouldScan = false
    private(set) var isRunning = false

    init(ratingService: CardRatingService, overlayController: OverlayWindowController) {
        self.ratingService     = ratingService
        self.overlayController = overlayController
    }

    func start() {
        guard !isRunning else { return }
        shouldScan = true
        isRunning  = true
        scanTask = Task { [weak self] in await self?.scanLoop() }
    }

    func stop() {
        shouldScan = false
        isRunning  = false
        scanTask?.cancel()
        scanTask = nil
        overlayController.hide()
    }

    private func scanLoop() async {
        while shouldScan {
            await scan()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private var isHearthstoneFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.localizedName?
            .lowercased().contains("hearthstone") == true
    }

    private func scan() async {
        guard shouldScan else { return }
        guard isHearthstoneFrontmost else {
            overlayController.hide()
            return
        }
        do {
            let frame = try await captureService.captureHearthstoneWindow()
            log.debug("Capture OK — \(Int(frame.image.width))×\(Int(frame.image.height))")

            let texts = try await ocrService.recognizeCards(in: frame)
            log.debug("OCR texts: \(texts)")

            let ratings = try await ratingService.ratings(for: texts)
            log.debug("Matched ratings: \(ratings.count) — \(ratings.map(\.card.name))")

            if ratings.count >= 3 {
                overlayController.show(ratings: Array(ratings.prefix(3)),
                                       windowFrame: frame.windowFrame)
            } else {
                overlayController.hide()
            }
        } catch CaptureError.hearthstoneNotRunning {
            log.debug("Hearthstone not running")
            overlayController.hide()
        } catch {
            log.error("Scan error: \(error)")
        }
    }
}
