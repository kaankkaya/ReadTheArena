import Foundation

/// Detects the hero selection screen from OCR text and returns stats for the offered classes.
actor HeroStatsService {
    /// Arena offers three classes; requiring all three avoids false positives from class names elsewhere.
    static let requiredHeroCount = 3

    private let dataSource: any HeroStatsDataSource

    init(dataSource: some HeroStatsDataSource) {
        self.dataSource = dataSource
    }

    /// Returns stats in the order the classes appear in `ocrTexts`, or an empty array if this is not the hero screen.
    func heroStats(for ocrTexts: [String]) async throws -> [HeroStats] {
        let classes = Self.detectClasses(in: ocrTexts)
        guard classes.count >= Self.requiredHeroCount else { return [] }
        let stats = try await dataSource.stats()
        return classes.compactMap { stats[$0] }
    }

    /// Exact (letters-only) class-name matches, unique, in input order.
    /// Substring matching is avoided so card text like "Mage spells" does not count.
    static func detectClasses(in ocrTexts: [String]) -> [HeroClass] {
        var found: [HeroClass] = []
        for text in ocrTexts {
            let normalized = HeroClass.normalize(text)
            guard let match = HeroClass.allCases.first(where: { $0.normalizedName == normalized }),
                  !found.contains(match) else { continue }
            found.append(match)
        }
        return found
    }
}
