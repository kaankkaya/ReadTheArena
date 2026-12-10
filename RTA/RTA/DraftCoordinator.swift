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
    private let packageSource: CardPackageSource
    private let overlayController: OverlayWindowController

    private var scanTask: Task<Void, Never>?
    private var shouldScan = false
    private(set) var isRunning = false

    private var lastSnapshot: GameLogSnapshot?
    /// Current deck card ids, duplicates included when `Decks.log` has the deck.
    private var deckCardIDs: [String] = []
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
    /// Option cards are about 0.19 apart; candidates closer than this compete for the same slot.
    private let minOptionGap: CGFloat = 0.1
    /// Lines above this (normalized, Vision y grows upward) are the title bar and banner.
    private let bannerMinY: CGFloat = 0.88
    /// Lines wider than this (e.g. "Choose a card for your deck:") span several cards.
    private let maxOptionLineWidth: CGFloat = 0.2
    /// Arena-pool cards with metadata, for matching options by rules text.
    private var textCandidates: [CardMetadata] = []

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
         packageSource: CardPackageSource,
         overlayController: OverlayWindowController) {
        self.packageSource     = packageSource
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
        hideOverlay()
    }

    /// What the overlay currently shows (also while hidden for focus), so it can be re-rated in place.
    private enum ShownOverlay {
        case draft(options: [CardRating], heroClass: HeroClass?, deckCardIDs: [String], windowFrame: CGRect?)
        case swap(draft: ArenaDraftState, preRedraftDeckstring: String?, windowFrame: CGRect?)
        case hero
    }
    private var shownOverlay: ShownOverlay?

    private func hideOverlay() {
        overlayController.hide()
        shownOverlay = nil
    }

    /// Re-rates the overlay on screen with the newly selected source, without waiting for a new scan.
    /// The same cards are looked up again; if one is missing from the new source, the screen is re-read.
    func ratingSourceChanged() async {
        textCandidates = []
        lastSnapshot = nil
        guard shouldScan else { return }
        let orderFront = overlayController.isVisible

        switch shownOverlay {
        case let .draft(options, heroClass, deckCardIDs, windowFrame):
            var updated: [CardRating] = []
            for option in options {
                guard let rating = try? await ratingService.rating(forCardID: option.card.id, name: option.card.name,
                                                                    heroClass: heroClass) else { break }
                updated.append(rating)
            }
            guard shouldScan else { return }
            guard updated.count == options.count else {
                hideOverlay()
                hiddenForFocus = false
                lastOptionNames = []
                needsScan = true
                return
            }
            let decorations = await decorations(for: updated, heroClass: heroClass, deckCardIDs: deckCardIDs)
            guard shouldScan else { return }
            overlayController.show(ratings: updated, decorations: decorations, windowFrame: windowFrame,
                                   orderFront: orderFront)
            shownOverlay = .draft(options: updated, heroClass: heroClass, deckCardIDs: deckCardIDs,
                                  windowFrame: windowFrame)
            lastOptionNames = updated.map(\.card.name)

        case let .swap(draft, preRedraftDeckstring, windowFrame):
            let swaps = await swapSuggestions(for: draft, preRedraftDeckstring: preRedraftDeckstring)
            guard shouldScan else { return }
            guard !swaps.isEmpty else {
                hideOverlay()
                discardShownKey = nil
                return
            }
            overlayController.show(swaps: swaps, windowFrame: windowFrame, orderFront: orderFront)

        case .hero, nil:
            // Hero stats do not depend on the card rating source.
            break
        }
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
            deckCardIDs = await resolveDeckCardIDs(snapshot)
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
            await handleDiscardScreen(draft: draft, preRedraftDeckstring: snapshot.preRedraftDeckstring,
                                      key: snapshot.discardKey)
            return
        }

        guard snapshot.isChoosing else {
            hideOverlay()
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
            hideOverlay()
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
                      deckCardIDs: deckCardIDs) {
            needsScan = false
        }
    }

    /// Redraft discard is not logged, so OCR looks for the "Discard N cards" prompt every few seconds
    /// while the logs say the player may be on that screen.
    private func handleDiscardScreen(draft: ArenaDraftState, preRedraftDeckstring: String?, key: String) async {
        guard Date().timeIntervalSince(lastDiscardScan) >= discardScanInterval else { return }
        lastDiscardScan = Date()
        do {
            let frame = try await captureService.captureHearthstoneWindow()
            let texts = try await ocrService.recognizeText(in: frame).map(\.text)
            guard isActive else { return }

            guard Self.isDiscardPrompt(texts) else {
                if discardShownKey == key {
                    log.debug("Discard screen left")
                    hideOverlay()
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
            let swaps = await swapSuggestions(for: draft, preRedraftDeckstring: preRedraftDeckstring)
            guard isActive, !swaps.isEmpty else { return }
            log.info("Swap suggestions: \(swaps.map { "\($0.incoming.name) > \($0.outgoing.name)" }, privacy: .public)")
            overlayController.show(swaps: swaps, windowFrame: frame.windowFrame)
            shownOverlay = .swap(draft: draft, preRedraftDeckstring: preRedraftDeckstring,
                                 windowFrame: frame.windowFrame)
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

    /// Fallback when banner names are unreadable. Each option is found by its name on one line or by its
    /// rules text, and placed at the x of the lines that identified it; the three best-supported cards at
    /// distinct positions win. No fixed layout is assumed, so the legendary group screen works too.
    private func resolveOptions(_ lines: [RecognizedText], heroClass: HeroClass?) async -> [CardRating]? {
        let cardLines = lines.filter { $0.boundingBox.width <= maxOptionLineWidth && $0.boundingBox.maxY < bannerMinY }

        if textCandidates.isEmpty {
            let pool = (try? await ratingService.ratedCardNames()) ?? []
            var seen = Set<String>()
            textCandidates = await synergyService.allMetadata().filter { pool.contains($0.name) && seen.insert($0.name).inserted }
        }

        var placed: [PlacedOption] = []
        for line in cardLines {
            if let rating = try? await ratingService.ratings(for: [line.text], heroClass: heroClass).first {
                placed.append(PlacedOption(rating: rating, x: line.boundingBox.midX, priority: PlacedOption.namePriority))
            }
        }
        let textMatches = CardTextMatcher.placedMatches(
            lines: cardLines.map { CardTextMatcher.PlacedLine(text: $0.text, x: $0.boundingBox.midX) },
            candidates: textCandidates)
        for match in textMatches {
            guard let rating = try? await ratingService.rating(forCardID: match.card.id, name: match.card.name,
                                                                heroClass: heroClass) else { continue }
            placed.append(PlacedOption(rating: rating, x: match.x, priority: 1 + match.coverage))
        }

        let chosen = PlacedOption.pickSlots(placed, count: 3, minGap: minOptionGap)
        return chosen.count == 3 ? chosen.map(\.rating) : nil
    }

    /// Synergy chips, legendary packages and the mana curve for the options on screen.
    private func decorations(for options: [CardRating], heroClass: HeroClass?,
                             deckCardIDs: [String]) async -> DraftDecorations {
        var result = DraftDecorations()
        result.synergies = await synergyService.hints(for: options.map(\.card), deckCardIDs: deckCardIDs)

        let meta = await synergyService.metadata(for: deckCardIDs + options.map(\.card.id))
        result.curve = ManaCurve.make(costs: deckCardIDs.compactMap { meta[$0]?.cost },
                                      optionCosts: options.compactMap { meta[$0.card.id]?.cost })

        for option in options {
            guard let package = await packageSource.package(forCardID: option.card.id, name: option.card.name,
                                                            heroClass: heroClass) else { continue }
            let packageMeta = await synergyService.metadata(for: package.cardIDs)
            var entries: [PackageInfo.Entry] = []
            for id in package.cardIDs {
                let info = packageMeta[id]
                let rating = try? await ratingService.rating(forCardID: id, name: info?.name, heroClass: heroClass)
                entries.append(PackageInfo.Entry(name: info?.name ?? rating?.card.name ?? id, cost: info?.cost,
                                                 rating: rating?.score, tier: rating?.tier,
                                                 label: rating?.scoreLabel))
            }
            result.packages[option.card.id] = PackageInfo(cards: entries, winRate: package.winRate)
        }
        return result
    }

    /// Arena.log deck snapshots list each card once; the deck code from `Decks.log` has the duplicates.
    private func resolveDeckCardIDs(_ snapshot: GameLogSnapshot) async -> [String] {
        if let code = snapshot.currentDeckstring, let ids = await synergyService.cardIDs(fromDeckstring: code) {
            return ids
        }
        return snapshot.draft?.cards.map(\.cardID) ?? []
    }

    private func swapSuggestions(for draft: ArenaDraftState, preRedraftDeckstring: String?) async -> [SwapSuggestion] {
        let heroClass = draft.heroCardID.flatMap(HeroClass.init(heroCardID:))
        var deck = draft.preRedraftCards
        if let code = preRedraftDeckstring, let ids = await synergyService.cardIDs(fromDeckstring: code) {
            deck = ids.map { DraftedCard(cardID: $0, name: nil) }
        }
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
        let ratings = (try? await ratingService.ratings(forCardIDs: deckCardIDs, heroClass: heroClass)) ?? []
        onDraftSummaryChange?(DraftSummary.make(from: draft, cardCount: deckCardIDs.count, ratings: ratings))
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

            let optionRegion = recognized.filter { $0.boundingBox.maxX < deckListMinX }
            var ratings = try await ratingService.ratings(for: optionRegion.map(\.text), heroClass: heroClass)
            if ratings.count < 3, let byColumn = await resolveOptions(optionRegion, heroClass: heroClass) {
                log.debug("Options matched per card: \(byColumn.map(\.card.name))")
                ratings = byColumn
            }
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
                let decorations = await decorations(for: options, heroClass: heroClass, deckCardIDs: deckCardIDs)
                guard isActive else { return false }
                overlayController.show(ratings: options,
                                       decorations: decorations,
                                       windowFrame: frame.windowFrame)
                shownOverlay = .draft(options: options, heroClass: heroClass, deckCardIDs: deckCardIDs,
                                      windowFrame: frame.windowFrame)
                return true
            }

            let heroStats = try await heroStatsService.heroStats(for: texts)
            guard isActive else { return false }
            if heroStats.count >= HeroStatsService.requiredHeroCount {
                log.debug("Hero screen — \(heroStats.map(\.heroClass.displayName))")
                overlayController.show(heroStats: Array(heroStats.prefix(HeroStatsService.requiredHeroCount)),
                                       windowFrame: frame.windowFrame)
                shownOverlay = .hero
                return true
            }

            hideOverlay()
            return false
        } catch CaptureError.permissionDenied {
            log.error("Screen Recording permission missing — stopping scan")
            stop()
            onPermissionDenied?()
        } catch CaptureError.hearthstoneNotRunning {
            log.debug("Hearthstone not running")
            hideOverlay()
        } catch {
            log.error("Scan error: \(error)")
        }
        return false
    }
}
