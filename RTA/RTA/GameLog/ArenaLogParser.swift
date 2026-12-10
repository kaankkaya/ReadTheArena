import Foundation

/// Applies `Arena.log` lines to an `ArenaDraftState`.
/// The log records picks and deck contents, but not the three options currently offered.
nonisolated enum ArenaLogParser {
    /// Updates `state` with the information in a single log line; unknown lines are ignored.
    static func apply(_ line: String, to state: inout ArenaDraftState) {
        let time = LogTime.secondsOfDay(line)
        if let id = value(after: "DraftManager.OnBegin - Got new draft deck with ID: ", in: line) {
            state = ArenaDraftState(deckID: id, mode: state.mode)
        } else if let id = value(after: "DraftManager.OnRedraftBegin - Got new redraft deck with ID: ", in: line) {
            state.deckID = id
            state.inRedraft = true
            state.redraftPicks = []
            state.redraftBeganAt = time
        } else if let rest = value(after: "DraftManager.OnChoicesAndContents - Draft Deck ID: ", in: line) {
            // A full deck snapshot follows (logged on resume), so start the card list over.
            let parts = rest.components(separatedBy: ", Hero Card = ")
            state.deckID = parts.first
            state.heroCardID = parts.count > 1 ? parts[1] : state.heroCardID
            state.cards = []
            state.cardsChangedAt = time
            // A snapshot after redraft picks means the discard happened; the snapshot is the final deck.
            if !state.redraftPicks.isEmpty {
                state.inRedraft = false
                state.redraftPicks = []
            }
        } else if let id = value(after: "DraftManager.OnChoicesAndContents - Draft deck contains card ", in: line) {
            state.cards.append(DraftedCard(cardID: id, name: nil))
        } else if let hero = value(after: "DraftManager.OnChosen(): hero=", in: line) {
            state.heroCardID = hero
        } else if let mode = value(after: "SetDraftMode - ", in: line) {
            state.mode = mode
            if mode == "NO_ACTIVE_DRAFT" || mode == "IN_REWARDS" {
                state.inRedraft = false
                state.redraftPicks = []
            }
        } else if let choice = value(after: "Client chooses: ", in: line), let pick = parseChoice(choice) {
            if pick.cardID.hasPrefix("HERO_") {
                state.heroCardID = pick.cardID
                state.heroName = pick.name
            } else {
                let card = DraftedCard(cardID: pick.cardID, name: pick.name)
                state.cards.append(card)
                state.cardsChangedAt = time
                if state.inRedraft { state.redraftPicks.append(card) }
            }
        }
    }

    /// Parses `Name (CARD_ID)`; names may contain commas and parentheses, so split on the last " (".
    static func parseChoice(_ text: String) -> (name: String, cardID: String)? {
        guard text.hasSuffix(")"), let open = text.range(of: " (", options: .backwards) else { return nil }
        let name = String(text[..<open.lowerBound])
        let id = String(text[open.upperBound..<text.index(before: text.endIndex)])
        guard !name.isEmpty, !id.isEmpty else { return nil }
        return (name, id)
    }

    private static func value(after marker: String, in line: String) -> String? {
        guard let range = line.range(of: marker) else { return nil }
        let value = line[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
