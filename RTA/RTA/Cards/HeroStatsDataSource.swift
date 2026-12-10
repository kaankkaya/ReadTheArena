import Foundation

/// Source of per-class Arena stats.
nonisolated protocol HeroStatsDataSource: Sendable {
    /// Returns the latest known stats for every class.
    func stats() async throws -> [HeroClass: HeroStats]
}

/// Performs the raw network fetch of class stats.
nonisolated protocol HeroStatsFetcher: Sendable {
    /// Downloads current stats from the remote source.
    func fetchStats() async throws -> [HeroStats]
}
