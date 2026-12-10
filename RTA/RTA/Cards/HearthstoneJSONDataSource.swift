import Foundation
import os.log

private let log = Logger(subsystem: "kaankaya.RTA", category: "HearthstoneJSONDataSource")

/// `CardMetadataDataSource` that persists metadata to disk and refetches it at most once a week.
actor HearthstoneJSONDataSource: CardMetadataDataSource {
    private struct CacheFile: Codable {
        /// Bumped when `CardMetadata` gains fields, so an older cache is refetched.
        var version: Int? = HearthstoneJSONDataSource.cacheVersion
        let fetchedAt: Date
        let cards: [CardMetadata]
    }

    static let cacheVersion = 2

    static let maxAge: TimeInterval = 7 * 86_400
    /// Without a backoff a failed fetch would be retried on every pick.
    static let failureBackoff: TimeInterval = 3_600

    private let fetcher: any CardMetadataFetcher
    private let cacheURL: URL
    private let now: @Sendable () -> Date

    private var cache: CacheFile?
    private var index: CardMetadataIndex?
    private var didLoadFromDisk = false
    private var lastFailure: Date?

    init(fetcher: some CardMetadataFetcher = HearthstoneJSONFetcher(),
         cacheURL: URL = HearthstoneJSONDataSource.defaultCacheURL,
         now: @escaping @Sendable () -> Date = Date.init) {
        self.fetcher  = fetcher
        self.cacheURL = cacheURL
        self.now      = now
    }

    /// `Application Support/<bundle id>/card_metadata.json` (inside the sandbox container).
    static var defaultCacheURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "kaankaya.RTA", isDirectory: true)
            .appendingPathComponent("card_metadata.json")
    }

    func metadata() async throws -> CardMetadataIndex {
        loadFromDiskIfNeeded()

        if let cache, let index, now().timeIntervalSince(cache.fetchedAt) < Self.maxAge {
            return index
        }

        if let lastFailure, now().timeIntervalSince(lastFailure) < Self.failureBackoff {
            if let index { return index }
            throw CrawlerError.badResponse
        }

        do {
            return try await fetch()
        } catch {
            if let index { return index }
            throw error
        }
    }

    func refresh() async throws {
        _ = try await fetch()
    }

    private func fetch() async throws -> CardMetadataIndex {
        do {
            let fresh = CacheFile(fetchedAt: now(), cards: try await fetcher.fetchCards())
            let freshIndex = CardMetadataIndex(fresh.cards)
            cache = fresh
            index = freshIndex
            lastFailure = nil
            save(fresh)
            log.debug("Fetched metadata for \(fresh.cards.count) cards")
            return freshIndex
        } catch {
            lastFailure = now()
            log.error("Card metadata fetch failed: \(error)")
            throw error
        }
    }

    private func loadFromDiskIfNeeded() {
        guard !didLoadFromDisk else { return }
        didLoadFromDisk = true
        guard let data = try? Data(contentsOf: cacheURL),
              let file = try? JSONDecoder().decode(CacheFile.self, from: data),
              file.version == Self.cacheVersion else { return }
        cache = file
        index = CardMetadataIndex(file.cards)
    }

    private func save(_ file: CacheFile) {
        do {
            try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(file).write(to: cacheURL, options: .atomic)
        } catch {
            log.error("Could not write card metadata cache: \(error)")
        }
    }
}
