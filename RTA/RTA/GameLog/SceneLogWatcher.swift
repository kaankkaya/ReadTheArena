import Foundation

/// Tracks the current game scene (`HUB`, `DRAFT`, `GAMEPLAY`, …) from `LoadingScreen.log`.
actor SceneLogWatcher {
    private let tailer: LogTailer
    private var scene: String?

    init(logsRoot: URL = LogTailer.defaultLogsRoot) {
        tailer = LogTailer(fileName: "LoadingScreen.log", logsRoot: logsRoot)
    }

    /// Returns the latest scene, or nil when the log is missing or no scene has loaded yet.
    func poll() async -> String? {
        guard let chunk = await tailer.readNewLines() else { return nil }
        if chunk.didReset { scene = nil }
        for line in chunk.lines {
            if let next = Self.parseSceneLoaded(line) { scene = next }
        }
        return scene
    }

    /// Extracts `currMode` from `LoadingScreen.OnSceneLoaded() - prevMode=HUB currMode=DRAFT`.
    nonisolated static func parseSceneLoaded(_ line: String) -> String? {
        guard line.contains("LoadingScreen.OnSceneLoaded()"),
              let range = line.range(of: "currMode=") else { return nil }
        let mode = line[range.upperBound...].prefix { !$0.isWhitespace }
        return mode.isEmpty ? nil : String(mode)
    }
}
