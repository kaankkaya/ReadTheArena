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
    private let synergyService: SynergyService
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
    /// The "Your Deck" list fills the right quarter of the window; option names sit left of this
    /// (normalized x). Without the cut, deck-list names stand in for unreadable option names.
    private let deckListMinX: CGFloat = 0.72

    /// Redraft discard screen: the step whose overlay is showing, and the step that is finished.
    private var discardShownKey: String?
    private var discardDoneKey: String?
    private var discardMisses = 0
    private var lastDiscardScan = Date.distantPast
    /// The discard screen is re-checked this often to notice when the player leaves it.
    private let discardScanInterval: TimeInterval = 2
    /// Gives up after this many scans without the discard prompt (e.g. the app started after the discard).
    private let maxDiscardMisses = 15

    /// Called when scanning stops because Screen Recording permission is missing.
    var onPermissionDenied: (() -> Void)?
    /// Called when the Arena deck read from Arena.log changes; nil means no active draft.
    var onDraftSummaryChange: ((DraftSummary?) -> Void)?

    init(ratingService: CardRatingService,
         heroStatsService: HeroStatsService,
         synergyService: SynergyService,
         overlayController: OverlayWindowController) {
        self.synergyService    = synergyService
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
        // A cancelled loop must not keep running beside the one a later start() creates.
        while isActive {
            await tick()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// False once stop() ran, even while a tick started before it is still awaiting.
    private var isActive: Bool { shouldScan && !Task.isCancelled }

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
            discardShownKey = nil
            return
        }

        guard snapshot.isAvailable else {
            hiddenForFocus = false
            // No logs (log.config not set up): fall back to scanning every tick.
            _ = await scan(heroClass: nil, deckCardIDs: [])
            return
        }

        if snapshot.mayBeDiscarding, snapshot.discardKey != discardDoneKey, let draft = snapshot.draft {
            await handleDiscardScreen(draft: draft, key: snapshot.discardKey)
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
        if await scan(heroClass: snapshot.draft?.heroCardID.flatMap(HeroClass.init(heroCardID:)),
                      deckCardIDs: snapshot.draft?.cards.map(\.cardID) ?? []) {
            needsScan = false
        }
    }

    /// Redraft discard is not logged, so OCR looks for the "Discard N cards" prompt every few seconds
    /// while the logs say the player may be on that screen.
    private func handleDiscardScreen(draft: ArenaDraftState, key: String) async {
        guard Date().timeIntervalSince(lastDiscardScan) >= discardScanInterval else { return }
        lastDiscardScan = Date()
        do {
            let frame = try await captureService.captureHearthstoneWindow()
            let texts = try await ocrService.recognizeText(in: frame).map(\.text)
            guard isActive else { return }

            guard Self.isDiscardPrompt(texts) else {
                if discardShownKey == key {
                    log.debug("Discard screen left")
                    overlayController.hide()
                    discardShownKey = nil
                    discardDoneKey = key
                } else {
                    discardMisses += 1
                    if discardMisses >= maxDiscardMisses { discardDoneKey = key }
                }
                return
            }

            discardMisses = 0
            guard discardShownKey != key else { return }
            let swaps = await swapSuggestions(for: draft)
            guard isActive, !swaps.isEmpty else { return }
            log.info("Swap suggestions: \(swaps.map { "\($0.incoming.name) > \($0.outgoing.name)" }, privacy: .public)")
            overlayController.show(swaps: swaps, windowFrame: frame.windowFrame)
            discardShownKey = key
        } catch CaptureError.permissionDenied {
            stop()
            onPermissionDenied?()
        } catch {
            log.error("Discard scan error: \(error)")
        }
    }

    nonisolated static func isDiscardPrompt(_ texts: [String]) -> Bool {
        texts.contains { $0.range(of: "Discard \\d+ cards?", options: [.regularExpression, .caseInsensitive]) != nil }
    }

    private func swapSuggestions(for draft: ArenaDraftState) async -> [SwapSuggestion] {
        let heroClass = draft.heroCardID.flatMap(HeroClass.init(heroCardID:))
        let deck = draft.preRedraftCards
        let picks = draft.redraftPicks
        let meta = await synergyService.metadata(for: (deck + picks).map(\.cardID))

        func swapCard(_ card: DraftedCard) async -> SwapCard {
            let info = meta[card.cardID]
            let name = card.name ?? info?.name
            let rating = try? await ratingService.rating(forCardID: card.cardID, name: name, heroClass: heroClass)
            return SwapCard(id: card.cardID, name: name ?? rating?.card.name ?? card.cardID,
                            score: rating?.score, meta: info)
        }

        var deckCards: [SwapCard] = []
        for card in deck { deckCards.append(await swapCard(card)) }
        var pickCards: [SwapCard] = []
        for card in picks { pickCards.append(await swapCard(card)) }
        return SwapAdvisor.suggest(deck: deckCards, picks: pickCards)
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
    private func scan(heroClass: HeroClass?, deckCardIDs: [String]) async -> Bool {
        guard shouldScan else { return false }
        do {
            let frame = try await captureService.captureHearthstoneWindow()
            log.debug("Capture OK — \(Int(frame.image.width))×\(Int(frame.image.height))")

            let recognized = try await ocrService.recognizeText(in: frame)
            let texts = recognized.map(\.text)
            log.debug("OCR texts: \(texts)")

            let optionTexts = recognized.filter { $0.boundingBox.maxX < deckListMinX }.map(\.text)
            let ratings = try await ratingService.ratings(for: optionTexts, heroClass: heroClass)
            log.debug("Matched ratings: \(ratings.count) — \(ratings.map(\.card.name))")

            if ratings.count >= 3 {
                // OCR is ordered left to right, matching the on-screen slots.
                let options = Array(ratings.prefix(3))
                let names = options.map(\.card.name)
                let sameSlots = zip(names, lastOptionNames).filter(==).count
                let inGrace = choiceChangedAt.map { Date().timeIntervalSince($0) < animationGrace } ?? false
                if inGrace ? sameSlots > 0 : sameSlots == names.count {
                    log.debug("Still showing previous options — retrying")
                    return false
                }
                guard isActive else { return false }
                lastOptionNames = names
                log.info("Current Scanned: [\(names.joined(separator: ", "), privacy: .public)]")
                let synergies = await synergyService.hints(for: options.map(\.card), deckCardIDs: deckCardIDs)
                guard isActive else { return false }
                overlayController.show(ratings: options,
                                       synergies: synergies,
                                       windowFrame: frame.windowFrame)
                return true
            }

            let heroStats = try await heroStatsService.heroStats(for: texts)
            guard isActive else { return false }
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
