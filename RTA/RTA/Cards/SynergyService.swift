import Foundation
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "SynergyService")

/// One synergy chip shown under an offered card.
nonisolated struct SynergyHint: Sendable, Equatable, Hashable {
    enum Kind: Sendable, Equatable, Hashable {
        /// The option rewards a topic the deck already has `count` cards of.
        case payoff(count: Int)
        /// The option belongs to a topic that `count` deck cards reward.
        case enabler(count: Int)
        /// The option's cost fills a gap in the mana curve.
        case curve
    }

    let kind: Kind
    /// Topic name, e.g. "Dragon", "Holy", "Deathrattle"; empty for `.curve`.
    let topic: String

    var label: String {
        switch kind {
        case .payoff(let count):  "\(topic) ×\(count)"
        case .enabler(let count): "\(topic) ↑\(count)"
        case .curve:              "Curve ↑"
        }
    }

    var count: Int {
        switch kind {
        case .payoff(let count), .enabler(let count): count
        case .curve: 0
        }
    }
}

/// A tribe, spell school, card type or keyword that cards can provide ("members") or reward ("payoffs").
nonisolated struct SynergyTopic: Sendable {
    let name: String
    /// Regex for how card text names the topic, e.g. `Dragons?`.
    let term: String
    var races: [String] = []
    var school: String?
    var types: [String] = []
    var memberMechanics: [String] = []
    /// Extra regex that marks membership (e.g. `Freezes?` for cards that freeze without the keyword tag).
    var memberPattern: String?
    var payoffMechanics: [String] = []
    /// The card's own keyword label (e.g. "Deathrattle:") is removed before looking for payoff wording.
    var ownLabel: String?
    /// Extra regex that marks a payoff on its own (e.g. `Overloaded`).
    var payoffPattern: String?
    /// Keywords like Excavate whose cards reward each other: members are payoffs and vice versa.
    var isSelfSynergy = false
    /// Count generator wording ("Summon a Dragon") as membership.
    var countsGenerators = true

    func isMember(_ card: CardMetadata) -> Bool {
        if !races.isEmpty, card.races.contains(where: { races.contains($0) || $0 == "ALL" }) { return true }
        if let school, card.spellSchool == school { return true }
        if let type = card.type, types.contains(type) { return true }
        if card.mechanics.contains(where: memberMechanics.contains) { return true }
        if let memberPattern, SynergyText.matches(card.text, memberPattern) { return true }
        if isSelfSynergy { return SynergyText.matches(card.text, "\\b(\(term))\\b") }
        return countsGenerators && SynergyText.matches(card.text, SynergyText.generatorPattern(term))
    }

    func isPayoff(_ card: CardMetadata) -> Bool {
        if isSelfSynergy { return isMember(card) }
        if card.mechanics.contains(where: payoffMechanics.contains) { return true }
        var text = card.text
        if let ownLabel { text = text.replacingOccurrences(of: ownLabel, with: "") }
        // Granting a keyword ("Give a friendly minion Divine Shield") provides it rather than rewarding it.
        if !memberMechanics.isEmpty {
            text = text.replacingOccurrences(of: SynergyText.generatorPattern(term), with: "",
                                             options: [.regularExpression, .caseInsensitive])
        }
        if let payoffPattern, SynergyText.matches(text, payoffPattern) { return true }
        return SynergyText.matches(text, SynergyText.payoffPattern(term))
    }
}

/// Wording rules that tell a payoff ("for each Dragon you're holding") from a generator ("Summon a 2/2 Dragon").
nonisolated enum SynergyText {
    private static let article = "(?:a|an|two|three|\\d+|another|the)"
    private static let filler  = "(?:[\\w/'-]+ ){0,2}"

    static func payoffPattern(_ term: String) -> String {
        let t = "(?:\(term))"
        let alternatives = [
            "\\b(?:your|friendly|each|other)\\b (?:\(filler))?\(t)\\b",
            "\\b\(t) (?:you're|you are|you) (?:holding|control)\\b",
            // Lowercase "costs" only: "Taunt Costs (1) less…" is a keyword followed by a new sentence.
            "\\b\(t) (?:in your hand|in your deck|this game|(?-i:costs?))\\b",
            "\\b(?:holding|draw|played|summoned)\\b \(article)? ?(?:\(filler))?\(t)\\b",
            "\\b(?:whenever|after) you (?:play|summon|cast|draw) \(article) (?:\(filler))?\(t)\\b",
            "\\bfor each (?:\(filler))?\(t)\\b",
            "\\bif you(?:'re| are)? (?:holding|have|control) \(article) (?:\(filler))?\(t)\\b",
            "\\b(?:your|friendly|other) (?:\(filler))?minions? with \(t)\\b",
            "\\bloses? \(t)\\b",
        ]
        return alternatives.joined(separator: "|")
    }

    static func generatorPattern(_ term: String) -> String {
        "\\b(?:summon|discover|get|add|shuffle|transform into|give|craft|equip)s?\\b (?:[\\w/'(){}-]+ ){0,5}(?:\(term))\\b"
    }

    static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

/// Computes synergy chips for offered cards against the cards already drafted.
actor SynergyService {
    nonisolated static let topics: [SynergyTopic] = {
        let tribes: [(String, String, String)] = [
            ("Beast", "BEAST", "Beasts?"),
            ("Dragon", "DRAGON", "Dragons?"),
            ("Mech", "MECHANICAL", "Mechs?"),
            ("Murloc", "MURLOC", "Murlocs?"),
            ("Demon", "DEMON", "Demons?(?! Hunter)"),
            ("Elemental", "ELEMENTAL", "Elementals?"),
            ("Pirate", "PIRATE", "Pirates?"),
            ("Naga", "NAGA", "Naga"),
            ("Undead", "UNDEAD", "Undead"),
            ("Totem", "TOTEM", "Totems?"),
            ("Quilboar", "QUILBOAR", "Quilboar"),
            ("Draenei", "DRAENEI", "Draenei"),
        ]
        let schools: [(String, String)] = [
            ("Fire", "FIRE"), ("Frost", "FROST"), ("Arcane", "ARCANE"), ("Nature", "NATURE"),
            ("Shadow", "SHADOW"), ("Holy", "HOLY"), ("Fel", "FEL"),
        ]
        var topics = tribes.map { name, race, term in
            var topic = SynergyTopic(name: name, term: term, races: [race])
            if race == "MECHANICAL" { topic.payoffMechanics = ["MAGNETIC"] }
            return topic
        }
        topics += schools.map { SynergyTopic(name: $0.0, term: "\($0.0) spells?", school: $0.1) }
        topics += [
            SynergyTopic(name: "Spell",
                         term: "(?<!Fire |Frost |Arcane |Nature |Shadow |Holy |Fel )spells?",
                         types: ["SPELL"], payoffMechanics: ["SPELLBURST", "SPELLPOWER"]),
            SynergyTopic(name: "Weapon", term: "weapons?", types: ["WEAPON"]),
            SynergyTopic(name: "Deathrattle", term: "Deathrattles?",
                         memberMechanics: ["DEATHRATTLE"], ownLabel: "Deathrattle:"),
            SynergyTopic(name: "Battlecry", term: "Battlecry|Battlecries",
                         memberMechanics: ["BATTLECRY"], ownLabel: "Battlecry:", countsGenerators: false),
            SynergyTopic(name: "Divine Shield", term: "Divine Shield", memberMechanics: ["DIVINE_SHIELD"]),
            SynergyTopic(name: "Taunt", term: "Taunt", memberMechanics: ["TAUNT"], countsGenerators: false),
            SynergyTopic(name: "Secret", term: "Secrets?", memberMechanics: ["SECRET"], ownLabel: "Secret:"),
            SynergyTopic(name: "Overload", term: "Overloaded", memberMechanics: ["OVERLOAD"],
                         payoffPattern: "\\b(?:Overloaded|Unlock)"),
            SynergyTopic(name: "Freeze", term: "Frozen", memberMechanics: ["FREEZE"],
                         memberPattern: "\\bFreezes?\\b", payoffPattern: "\\bFrozen\\b"),
            SynergyTopic(name: "Excavate", term: "Excavate", memberMechanics: ["EXCAVATE"], isSelfSynergy: true),
            SynergyTopic(name: "Imbue", term: "Imbue", isSelfSynergy: true),
            SynergyTopic(name: "Starship", term: "Starship", memberMechanics: ["STARSHIP_PIECE"],
                         isSelfSynergy: true),
        ]
        return topics
    }()

    /// Target Arena deck of 30 cards by cost bucket (1 covers 0–1, 7 covers 7+).
    nonisolated static let targetCurve: [Int: Double] = [1: 2, 2: 7, 3: 6, 4: 5, 5: 4, 6: 3, 7: 3]
    nonisolated static let minPicksForCurve = 5
    nonisolated static let maxHints = 3

    private let dataSource: any CardMetadataDataSource

    init(dataSource: some CardMetadataDataSource) {
        self.dataSource = dataSource
    }

    /// Returns chips per option card id; empty when metadata is unavailable.
    func hints(for options: [Card], deckCardIDs: [String]) async -> [String: [SynergyHint]] {
        let index: CardMetadataIndex
        do {
            index = try await dataSource.metadata()
        } catch {
            log.error("No card metadata: \(error)")
            return [:]
        }
        let deck = deckCardIDs.compactMap { index.card(id: $0) }
        var result: [String: [SynergyHint]] = [:]
        for option in options {
            guard let meta = index.card(id: option.id, name: option.name) else { continue }
            result[option.id] = Self.hints(for: meta, deck: deck)
        }
        return result
    }

    /// Metadata for the given card ids; empty when unavailable.
    func metadata(for cardIDs: [String]) async -> [String: CardMetadata] {
        guard let index = try? await dataSource.metadata() else { return [:] }
        var result: [String: CardMetadata] = [:]
        for id in cardIDs { if let meta = index.card(id: id) { result[id] = meta } }
        return result
    }

    /// Every collectible card's metadata; empty when unavailable.
    func allMetadata() async -> [CardMetadata] {
        guard let index = try? await dataSource.metadata() else { return [] }
        return Array(index.byID.values)
    }

    /// Expands a deck code into card ids (duplicates repeated); nil when it cannot be decoded.
    func cardIDs(fromDeckstring deckstring: String) async -> [String]? {
        guard let entries = Deckstring.decode(deckstring),
              let index = try? await dataSource.metadata() else { return nil }
        var ids: [String] = []
        for entry in entries {
            guard let card = index.byDbfId[entry.dbfId] else { continue }
            ids += Array(repeating: card.id, count: entry.count)
        }
        return ids.isEmpty ? nil : ids
    }

    /// Number of payoff/member links between `card` and `others` across all topics.
    nonisolated static func links(of card: CardMetadata, with others: [CardMetadata]) -> Int {
        topics.reduce(0) { total, topic in
            if topic.isPayoff(card) { return total + others.filter(topic.isMember).count }
            if topic.isMember(card) { return total + others.filter(topic.isPayoff).count }
            return total
        }
    }

    // MARK: - Rules

    /// Strongest synergies first (payoffs before enablers on ties); a curve chip always keeps its slot.
    nonisolated static func hints(for option: CardMetadata, deck: [CardMetadata]) -> [SynergyHint] {
        var synergies: [SynergyHint] = []

        for topic in topics {
            if topic.isPayoff(option) {
                let count = deck.filter(topic.isMember).count
                if count > 0 { synergies.append(SynergyHint(kind: .payoff(count: count), topic: topic.name)) }
                // A member/payoff card (e.g. a Dragon that rewards Dragons) shows one chip per topic.
                continue
            }
            if topic.isMember(option) {
                let count = deck.filter(topic.isPayoff).count
                if count > 0 { synergies.append(SynergyHint(kind: .enabler(count: count), topic: topic.name)) }
            }
        }

        synergies.sort { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            if case .payoff = lhs.kind, case .enabler = rhs.kind { return true }
            return false
        }

        let curve = fillsCurveGap(option, deck: deck)
        var hints = Array(synergies.prefix(curve ? maxHints - 1 : maxHints))
        if curve { hints.append(SynergyHint(kind: .curve, topic: "")) }
        return hints
    }

    nonisolated static func curveBucket(_ cost: Int) -> Int {
        min(max(cost, 1), 7)
    }

    nonisolated static func fillsCurveGap(_ option: CardMetadata, deck: [CardMetadata]) -> Bool {
        guard let cost = option.cost else { return false }
        let costed = deck.compactMap(\.cost)
        guard costed.count >= minPicksForCurve else { return false }
        let bucket = curveBucket(cost)
        let expected = (targetCurve[bucket] ?? 0) * Double(costed.count) / 30
        let have = Double(costed.filter { curveBucket($0) == bucket }.count)
        return have <= expected - 1
    }
}
