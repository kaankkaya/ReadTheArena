import Foundation
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "HSReplayHeroStatsDataSource")

/// `HeroStatsDataSource` that persists stats to disk and hits the network at most once per day.
actor HSReplayHeroStatsDataSource: HeroStatsDataSource {
    private struct CacheFile: Codable {
        let fetchedAt: Date
        let stats: [HeroStats]
    }

    static let maxAge: TimeInterval = 86_400
    /// Without a backoff a failed fetch would be retried on every one-second scan.
    static let failureBackoff: TimeInterval = 3_600

    private let fetcher: any HeroStatsFetcher
    private let cacheURL: URL
    private let now: @Sendable () -> Date

    private var cache: CacheFile?
    private var didLoadFromDisk = false
    private var lastFailure: Date?

    init(fetcher: some HeroStatsFetcher = HSReplayHeroStatsFetcher(),
         cacheURL: URL = HSReplayHeroStatsDataSource.defaultCacheURL,
         now: @escaping @Sendable () -> Date = Date.init) {
        self.fetcher  = fetcher
        self.cacheURL = cacheURL
        self.now      = now
    }

    /// `Application Support/<bundle id>/hero_stats.json` (inside the sandbox container).
    static var defaultCacheURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "kaankaya.RTA", isDirectory: true)
            .appendingPathComponent("hero_stats.json")
    }

    func stats() async throws -> [HeroClass: HeroStats] {
        loadFromDiskIfNeeded()

        if let cache, now().timeIntervalSince(cache.fetchedAt) < Self.maxAge {
            return Self.index(cache.stats)
        }

        if let lastFailure, now().timeIntervalSince(lastFailure) < Self.failureBackoff {
            if let cache { return Self.index(cache.stats) }
            throw CrawlerError.badResponse
        }

        do {
            let fresh = CacheFile(fetchedAt: now(), stats: try await fetcher.fetchStats())
            cache = fresh
            lastFailure = nil
            save(fresh)
            log.debug("Fetched hero stats for \(fresh.stats.count) classes")
            return Self.index(fresh.stats)
        } catch {
            lastFailure = now()
            log.error("Hero stats fetch failed: \(error)")
            if let cache { return Self.index(cache.stats) }
            throw error
        }
    }

    private func loadFromDiskIfNeeded() {
        guard !didLoadFromDisk else { return }
        didLoadFromDisk = true
        guard let data = try? Data(contentsOf: cacheURL) else { return }
        cache = try? JSONDecoder().decode(CacheFile.self, from: data)
    }

    private func save(_ file: CacheFile) {
        do {
            try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(file).write(to: cacheURL, options: .atomic)
        } catch {
            log.error("Could not write hero stats cache: \(error)")
        }
    }

    private static func index(_ stats: [HeroStats]) -> [HeroClass: HeroStats] {
        Dictionary(stats.map { ($0.heroClass, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
