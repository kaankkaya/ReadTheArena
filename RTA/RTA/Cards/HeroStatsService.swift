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
        for text in joinSplitClassNames(ocrTexts.map(HeroClass.normalize)) {
            let normalized = text
            guard let match = HeroClass.allCases.first(where: { $0.normalizedName == normalized }),
                  !found.contains(match) else { continue }
            found.append(match)
        }
        return found
    }

    /// Two-word class labels are drawn on two lines ("DEATH" over "KNIGHT"), which OCR reads as separate
    /// lines, not necessarily adjacent. Each first word is joined with the nearest matching second word.
    /// Lines arrive sorted left to right, so the nearest index is the nearest label on screen.
    static func joinSplitClassNames(_ lines: [String]) -> [String] {
        var lines = lines
        for (first, second) in [("death", "knight"), ("demon", "hunter")] {
            for index in lines.indices where lines[index] == first {
                let partner = lines.indices
                    .filter { lines[$0] == second && $0 != index }
                    .min { abs($0 - index) < abs($1 - index) }
                guard let partner else { continue }
                lines[min(index, partner)] = first + second
                lines[max(index, partner)] = ""
            }
        }
        return lines
    }
}
