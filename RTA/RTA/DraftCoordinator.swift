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
    /// Approximate normalized x of the three option cards; refined per frame by clustering.
    private let optionColumnSeeds: [CGFloat] = [0.18, 0.37, 0.56]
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
            let synergies = await synergyService.hints(for: updated.map(\.card), deckCardIDs: deckCardIDs)
            guard shouldScan else { return }
            overlayController.show(ratings: updated, synergies: synergies, windowFrame: windowFrame,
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

    /// Fallback when banner names are unreadable: groups OCR lines into the three cards and identifies
    /// each card by its name if readable, otherwise by its rules text. Nil unless all three resolve.
    private func resolveByColumns(_ lines: [RecognizedText], heroClass: HeroClass?) async -> [CardRating]? {
        let cardLines = lines.filter { $0.boundingBox.width <= maxOptionLineWidth }
        let columns = Self.groupIntoColumns(cardLines, seeds: optionColumnSeeds)
        guard columns.count == 3, columns.allSatisfy({ !$0.isEmpty }) else { return nil }

        if textCandidates.isEmpty {
            let pool = (try? await ratingService.ratedCardNames()) ?? []
            var seen = Set<String>()
            textCandidates = await synergyService.allMetadata().filter { pool.contains($0.name) && seen.insert($0.name).inserted }
        }

        var result: [CardRating] = []
        for column in columns {
            let texts = column.map(\.text)
            if let byName = try? await ratingService.ratings(for: texts, heroClass: heroClass).first {
                result.append(byName)
                continue
            }
            guard let card = CardTextMatcher.bestMatch(ocrLines: texts, candidates: textCandidates),
                  let rating = try? await ratingService.rating(forCardID: card.id, name: card.name,
                                                                 heroClass: heroClass)
            else { return nil }
            result.append(rating)
        }
        return result
    }

    /// 1-D k-means on line centers, seeded with the usual card positions.
    nonisolated static func groupIntoColumns(_ lines: [RecognizedText], seeds: [CGFloat]) -> [[RecognizedText]] {
        var centers = seeds
        var groups: [[RecognizedText]] = []
        for _ in 0..<5 {
            groups = Array(repeating: [], count: centers.count)
            for line in lines {
                let x = line.boundingBox.midX
                let nearest = centers.indices.min { abs(centers[$0] - x) < abs(centers[$1] - x) }!
                groups[nearest].append(line)
            }
            centers = zip(centers, groups).map { center, group in
                group.isEmpty ? center : group.map(\.boundingBox.midX).reduce(0, +) / CGFloat(group.count)
            }
        }
        // Top to bottom (Vision's y grows upward).
        return groups.map { $0.sorted { $0.boundingBox.maxY > $1.boundingBox.maxY } }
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
            if ratings.count < 3, let byColumn = await resolveByColumns(optionRegion, heroClass: heroClass) {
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
                let synergies = await synergyService.hints(for: options.map(\.card), deckCardIDs: deckCardIDs)
                guard isActive else { return false }
                overlayController.show(ratings: options,
                                       synergies: synergies,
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
