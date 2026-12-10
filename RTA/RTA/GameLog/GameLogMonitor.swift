import Foundation

/// What the game logs say about the current screen.
nonisolated struct GameLogSnapshot: Sendable, Equatable {
    let scene: String?
    let draft: ArenaDraftState?

    /// False when logging is disabled in log.config; callers should fall back to continuous OCR.
    var isAvailable: Bool { scene != nil && draft != nil }

    /// The player is on a screen that offers heroes or cards.
    var isChoosing: Bool { scene == "DRAFT" && draft?.isDrafting == true }

    /// Changes whenever a new set of options appears: draft start, hero pick, or card pick.
    var choiceKey: String {
        guard let draft else { return "" }
        return "\(draft.deckID ?? "-")|\(draft.heroCardID ?? "-")|\(draft.cards.count)"
    }
}

/// Combines `LoadingScreen.log` and `Arena.log` so OCR only runs when new options are on screen.
actor GameLogMonitor {
    private let scenes: SceneLogWatcher
    private let arena: ArenaLogWatcher

    init(logsRoot: URL = LogTailer.defaultLogsRoot) {
        scenes = SceneLogWatcher(logsRoot: logsRoot)
        arena  = ArenaLogWatcher(logsRoot: logsRoot)
    }

    /// Reads new lines from both logs.
    func poll() async -> GameLogSnapshot {
        GameLogSnapshot(scene: await scenes.poll(), draft: await arena.poll())
    }
}
