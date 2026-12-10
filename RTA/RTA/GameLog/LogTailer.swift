import Foundation
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "LogTailer")

/// Incrementally reads one log file from the newest Hearthstone log session folder.
actor LogTailer {
    /// Hearthstone writes one `Hearthstone_YYYY_MM_DD_HH_MM_SS` folder per launch here.
    static let defaultLogsRoot = URL(fileURLWithPath: "/Applications/Hearthstone/Logs", isDirectory: true)

    /// New complete lines since the last read; `didReset` means the file changed and earlier state is invalid.
    struct Chunk: Sendable {
        let lines: [String]
        let didReset: Bool
    }

    private let fileName: String
    private let logsRoot: URL
    private var currentFile: URL?
    private var offset: UInt64 = 0
    private var partialLine = ""

    init(fileName: String, logsRoot: URL = LogTailer.defaultLogsRoot) {
        self.fileName = fileName
        self.logsRoot = logsRoot
    }

    /// Returns nil when the log file does not exist (e.g. logging disabled in log.config).
    func readNewLines() -> Chunk? {
        guard let file = latestLogFile() else { return nil }

        var didReset = false
        if file != currentFile {
            log.debug("Watching \(file.path)")
            currentFile = file
            resetPosition()
            didReset = true
        }

        guard let handle = try? FileHandle(forReadingFrom: file) else { return Chunk(lines: [], didReset: didReset) }
        defer { try? handle.close() }

        let size = (try? handle.seekToEnd()) ?? 0
        if size < offset {
            resetPosition()
            didReset = true
        }
        guard size > offset else { return Chunk(lines: [], didReset: didReset) }

        do {
            try handle.seek(toOffset: offset)
            let data = try handle.readToEnd() ?? Data()
            offset += UInt64(data.count)
            var lines = (partialLine + String(decoding: data, as: UTF8.self)).components(separatedBy: "\n")
            // The game may be mid-write; keep the unterminated tail for the next read.
            partialLine = lines.removeLast()
            return Chunk(lines: lines.filter { !$0.isEmpty }, didReset: didReset)
        } catch {
            log.error("Could not read \(self.fileName): \(error)")
            return Chunk(lines: [], didReset: didReset)
        }
    }

    private func resetPosition() {
        offset = 0
        partialLine = ""
    }

    private func latestLogFile() -> URL? {
        let folders = (try? FileManager.default.contentsOfDirectory(at: logsRoot,
                                                                    includingPropertiesForKeys: nil)) ?? []
        // Folder names embed a zero-padded timestamp, so lexical order is chronological.
        return folders
            .filter { $0.lastPathComponent.hasPrefix("Hearthstone_") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .lazy
            .map { $0.appendingPathComponent(self.fileName) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
