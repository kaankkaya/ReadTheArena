import Foundation

/// Tails `Arena.log` in the newest Hearthstone log session folder.
actor ArenaLogWatcher: ArenaLogSource {
    private let tailer: LogTailer
    private var state = ArenaDraftState()

    init(logsRoot: URL = LogTailer.defaultLogsRoot) {
        tailer = LogTailer(fileName: "Arena.log", logsRoot: logsRoot)
    }

    func poll() async -> ArenaDraftState? {
        guard let chunk = await tailer.readNewLines() else { return nil }
        if chunk.didReset { state = ArenaDraftState() }
        for line in chunk.lines { ArenaLogParser.apply(line, to: &state) }
        return state
    }
}
