import Foundation

/// Hearthstone log lines start with a level and a time of day: `D 05:49:44.4136410 …`.
/// Times from different log files of one session share a clock, so they order events across files.
nonisolated enum LogTime {
    /// Seconds since midnight, or nil when the line has no timestamp.
    static func secondsOfDay(_ line: String) -> Double? {
        let parts = line.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2 else { return nil }
        let clock = parts[1].split(separator: ":")
        guard clock.count == 3, let h = Double(clock[0]), let m = Double(clock[1]), let s = Double(clock[2]) else {
            return nil
        }
        return h * 3600 + m * 60 + s
    }
}
