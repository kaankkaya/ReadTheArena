import Foundation

/// Hearthstone class, keyed by HSReplay's `deck_class` id.
nonisolated enum HeroClass: Int, CaseIterable, Codable, Sendable {
    case deathKnight = 1
    case druid       = 2
    case hunter      = 3
    case mage        = 4
    case paladin     = 5
    case priest      = 6
    case rogue       = 7
    case shaman      = 8
    case warlock     = 9
    case warrior     = 10
    case demonHunter = 14

    /// Name as shown in the game UI.
    var displayName: String {
        switch self {
        case .deathKnight: "Death Knight"
        case .druid:       "Druid"
        case .hunter:      "Hunter"
        case .mage:        "Mage"
        case .paladin:     "Paladin"
        case .priest:      "Priest"
        case .rogue:       "Rogue"
        case .shaman:      "Shaman"
        case .warlock:     "Warlock"
        case .warrior:     "Warrior"
        case .demonHunter: "Demon Hunter"
        }
    }

    /// Maps a hero card id such as `HERO_04`, `HERO_04al_Uther` or `HERO_08av_Jaina_hnv` to its class.
    init?(heroCardID: String) {
        guard heroCardID.hasPrefix("HERO_") else { return nil }
        let digits = heroCardID.dropFirst(5).prefix(2)
        guard digits.count == 2, let number = Int(digits) else { return nil }
        // Hero card numbering differs from deck_class ids.
        let byHeroNumber: [Int: HeroClass] = [
            1: .warrior, 2: .shaman, 3: .rogue, 4: .paladin, 5: .hunter, 6: .druid,
            7: .warlock, 8: .mage, 9: .priest, 10: .demonHunter, 11: .deathKnight,
        ]
        guard let heroClass = byHeroNumber[number] else { return nil }
        self = heroClass
    }

    /// Tab id on heartharena.com/tierlist, e.g. `death-knight`.
    var tierListSlug: String { displayName.lowercased().replacingOccurrences(of: " ", with: "-") }

    /// Lowercased letters-only form used to compare against OCR output.
    var normalizedName: String { HeroClass.normalize(displayName) }

    /// Strips everything but letters and lowercases, so "DEMON HUNTER" and "Demon-Hunter" compare equal.
    static func normalize(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter { CharacterSet.letters.contains($0) }.map(Character.init))
    }
}
