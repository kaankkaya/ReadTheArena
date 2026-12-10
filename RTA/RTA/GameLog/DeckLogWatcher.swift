import Foundation

/// A deck as written to `Decks.log`: its id, deck code and when it was logged.
nonisolated struct LoggedDeck: Sendable, Equatable {
    enum Kind: Sendable, Equatable {
        /// "Finished Editing Deck:" — written when the redraft discard is confirmed.
        case finishedEditing
        /// "Starting Arena Game With Deck:" — written when an Arena game starts.
        case startingGame
    }

    let deckID: String
    let deckstring: String
    let kind: Kind
    /// Seconds since midnight (see `LogTime`).
    let time: Double
}

/// Arena-relevant state from `Decks.log`.
nonisolated struct DeckLogState: Sendable, Equatable {
    /// Latest logged deck per deck id.
    var decks: [String: LoggedDeck] = [:]

    private var pendingKind: LoggedDeck.Kind?
    private var pendingTime: Double?
    private var pendingID: String?

    /// Applies one `Decks.log` line. A deck entry spans a header, `### name`, `# Deck ID: N` and the deck code.
    mutating func apply(_ line: String) {
        if line.contains("Finished Editing Deck:") {
            begin(.finishedEditing, line)
        } else if line.contains("Starting Arena Game With Deck:") {
            begin(.startingGame, line)
        } else if pendingKind != nil, let range = line.range(of: "# Deck ID: ") {
            pendingID = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
        } else if let kind = pendingKind, let id = pendingID, let time = pendingTime,
                  let code = Self.deckCode(in: line) {
            decks[id] = LoggedDeck(deckID: id, deckstring: code, kind: kind, time: time)
            pendingKind = nil
            pendingID = nil
        } else if pendingID != nil, !line.contains("###") {
            // Something other than the deck code followed the id: drop the entry.
            pendingKind = nil
            pendingID = nil
        }
    }

    private mutating func begin(_ kind: LoggedDeck.Kind, _ line: String) {
        pendingKind = kind
        pendingTime = LogTime.secondsOfDay(line)
        pendingID = nil
    }

    /// The last token of a line, when it looks like a base64 deck code (`AAE…`).
    static func deckCode(in line: String) -> String? {
        guard let token = line.split(separator: " ").last, token.hasPrefix("AAE") else { return nil }
        return String(token)
    }
}

/// Tails `Decks.log` in the newest Hearthstone log session folder.
actor DeckLogWatcher {
    private let tailer: LogTailer
    private var state = DeckLogState()

    init(logsRoot: URL = LogTailer.defaultLogsRoot) {
        tailer = LogTailer(fileName: "Decks.log", logsRoot: logsRoot)
    }

    /// Returns nil when the log is missing (`[Decks]` logging disabled).
    func poll() async -> DeckLogState? {
        guard let chunk = await tailer.readNewLines() else { return nil }
        if chunk.didReset { state = DeckLogState() }
        for line in chunk.lines { state.apply(line) }
        return state
    }
}
