import Foundation
import os.log
import AppKit

private let log = Logger(subsystem: "kaankaya.RTA", category: "DraftCoordinator")

/// Orchestrates the full draft-detection pipeline on the main actor.
/// Heavy work (capture, OCR, rating lookup) runs on background actors via await.
///
/// When game logs are available, OCR only runs while the player is choosing (DRAFT scene + drafting)
/// and only until the current options have been recognized; the next pick in Arena.log re-arms it.
@MainActor
final class DraftCoordinator {
    private let captureService = ScreenCaptureService()
    private let ocrService     = VisionOCRService()
    private let logMonitor     = GameLogMonitor()
    private let ratingService:   CardRatingService
    private let heroStatsService: HeroStatsService
    private let overlayController: OverlayWindowController

    private var scanTask: Task<Void, Never>?
    private var shouldScan = false
    private(set) var isRunning = false

    private var lastSnapshot: GameLogSnapshot?
    private var lastChoiceKey: String?
    /// True until the options currently on screen have been recognized.
    private var needsScan = true
    /// True when a valid overlay was hidden only because Hearthstone lost focus.
    private var hiddenForFocus = false
    /// Card names last shown on the overlay, in slot order (left to right).
    private var lastOptionNames: [String] = []
    /// When Arena.log last reported a pick; the old options animate out for a few seconds after it.
    private var choiceChangedAt: Date?
    private let animationGrace: TimeInterval = 4

    /// Called when scanning stops because Screen Recording permission is missing.
    var onPermissionDenied: (() -> Void)?
    /// Called when the Arena deck read from Arena.log changes; nil means no active draft.
    var onDraftSummaryChange: ((DraftSummary?) -> Void)?

    init(ratingService: CardRatingService,
         heroStatsService: HeroStatsService,
         overlayController: OverlayWindowController) {
        self.ratingService     = ratingService
        self.heroStatsService  = heroStatsService
        self.overlayController = overlayController
    }

    func start() {
        guard !isRunning else { return }
        shouldScan = true
        isRunning  = true
        needsScan  = true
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
            await tick()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private var isHearthstoneFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.localizedName?
            .lowercased().contains("hearthstone") == true
    }

    private func tick() async {
        let snapshot = await logMonitor.poll()
        if snapshot != lastSnapshot {
            lastSnapshot = snapshot
            await publishSummary(for: snapshot.draft)
        }

        guard isHearthstoneFrontmost else {
            overlayController.hide()
            if !needsScan { hiddenForFocus = true }
            return
        }

        guard snapshot.isAvailable else {
            hiddenForFocus = false
            // No logs (log.config not set up): fall back to scanning every tick.
            _ = await scan(heroClass: nil)
            return
        }

        guard snapshot.isChoosing else {
            overlayController.hide()
            hiddenForFocus = false
            lastChoiceKey = nil
            // Re-entering the draft shows the same options again; they must not look stale.
            lastOptionNames = []
            needsScan = true
            return
        }

        if snapshot.choiceKey != lastChoiceKey {
            log.debug("New options (\(snapshot.choiceKey)) — scanning")
            lastChoiceKey = snapshot.choiceKey
            choiceChangedAt = Date()
            overlayController.hide()
            hiddenForFocus = false
            needsScan = true
        }

        if hiddenForFocus {
            // Same options as before the game lost focus: show the cached overlay, no OCR.
            hiddenForFocus = false
            overlayController.reveal()
        }

        guard needsScan else { return }
        if await scan(heroClass: snapshot.draft?.heroCardID.flatMap(HeroClass.init(heroCardID:))) {
            needsScan = false
        }
    }

    private func publishSummary(for draft: ArenaDraftState?) async {
        guard let draft, draft.hasActiveDraft else {
            onDraftSummaryChange?(nil)
            return
        }
        let heroClass = draft.heroCardID.flatMap(HeroClass.init(heroCardID:))
        let ratings = (try? await ratingService.ratings(forCardIDs: draft.cards.map(\.cardID),
                                                        heroClass: heroClass)) ?? []
        onDraftSummaryChange?(DraftSummary.make(from: draft, ratings: ratings))
    }

    /// Captures, recognizes and shows an overlay; returns true once options were recognized.
    /// Right after a pick, any card in the same slot as the previous overlay means the old options
    /// are still animating out. After the grace period only an identical set counts as stale, so a
    /// card reoffered in the same slot still gets an overlay.
    private func scan(heroClass: HeroClass?) async -> Bool {
        guard shouldScan else { return false }
        do {
            let frame = try await captureService.captureHearthstoneWindow()
            log.debug("Capture OK — \(Int(frame.image.width))×\(Int(frame.image.height))")

            let texts = try await ocrService.recognizeText(in: frame).map(\.text)
            log.debug("OCR texts: \(texts)")

            let ratings = try await ratingService.ratings(for: texts, heroClass: heroClass)
            log.debug("Matched ratings: \(ratings.count) — \(ratings.map(\.card.name))")

            if ratings.count >= 3 {
                // OCR is ordered left to right, so the deck list on the right comes after the options.
                let options = Array(ratings.prefix(3))
                let names = options.map(\.card.name)
                let sameSlots = zip(names, lastOptionNames).filter(==).count
                let inGrace = choiceChangedAt.map { Date().timeIntervalSince($0) < animationGrace } ?? false
                if inGrace ? sameSlots > 0 : sameSlots == names.count {
                    log.debug("Still showing previous options — retrying")
                    return false
                }
                lastOptionNames = names
                overlayController.show(ratings: options,
                                       windowFrame: frame.windowFrame)
                return true
            }

            let heroStats = try await heroStatsService.heroStats(for: texts)
            if heroStats.count >= HeroStatsService.requiredHeroCount {
                log.debug("Hero screen — \(heroStats.map(\.heroClass.displayName))")
                overlayController.show(heroStats: Array(heroStats.prefix(HeroStatsService.requiredHeroCount)),
                                       windowFrame: frame.windowFrame)
                return true
            }

            overlayController.hide()
            return false
        } catch CaptureError.permissionDenied {
            log.error("Screen Recording permission missing — stopping scan")
            stop()
            onPermissionDenied?()
        } catch CaptureError.hearthstoneNotRunning {
            log.debug("Hearthstone not running")
            overlayController.hide()
        } catch {
            log.error("Scan error: \(error)")
        }
        return false
    }
}
