import XCTest
@testable import RTA

final class HeroStatsServiceTests: XCTestCase {
    func testDetectClassesKeepsOrderAndIgnoresDuplicates() {
        let classes = HeroStatsService.detectClasses(in: ["PALADIN", "Draft", "Death Knight", "Mage", "Paladin"])
        XCTAssertEqual(classes, [.paladin, .deathKnight, .mage])
    }

    func testDetectClassesJoinsTwoLineLabels() {
        // Real OCR from the hero screen: "Death Knight" read as two lines, "KNIGHT" first.
        let texts = ["Lava Lord Bolvar", "KNIGHT", "DEATH", "Choose Your Hero:", "Jungle Explorer Yrel",
                     "Draft Your Deck", "PALADIN", "Earthen Brann", "HUNTER", "0/30"]
        XCTAssertEqual(HeroStatsService.detectClasses(in: texts), [.deathKnight, .paladin, .hunter])
    }

    func testDemonHunterPairsWithNearestHunter() {
        let texts = ["DEMON", "HUNTER", "MAGE", "HUNTER"]
        XCTAssertEqual(HeroStatsService.detectClasses(in: texts), [.demonHunter, .mage, .hunter])
    }

    func testDetectClassesIgnoresSubstrings() {
        let classes = HeroStatsService.detectClasses(in: ["Your Mage spells cost (1) less", "ROGUE - SHAMAN"])
        XCTAssertTrue(classes.isEmpty)
    }

    func testHeroStatsReturnsStatsForHeroScreen() async throws {
        let service = HeroStatsService(dataSource: StubHeroSource())
        let stats = try await service.heroStats(for: ["Hunter", "Demon Hunter", "Warlock"])
        XCTAssertEqual(stats.map(\.heroClass), [.hunter, .demonHunter, .warlock])
    }

    func testHeroStatsEmptyWhenFewerThanThreeClasses() async throws {
        let service = HeroStatsService(dataSource: StubHeroSource())
        let stats = try await service.heroStats(for: ["Hunter", "Fireball"])
        XCTAssertTrue(stats.isEmpty)
    }
}

final class HSReplayHeroStatsTests: XCTestCase {
    private let sampleJSON = Data("""
    {"data":[{"deck_class":1,"win_rate":53.49,"num_drafts":1306,"pick_rate":85.09,"pct_7_plus":13.32},
             {"deck_class":14,"win_rate":34.0,"num_drafts":37,"pick_rate":2.34,"pct_7_plus":0.0},
             {"deck_class":99,"win_rate":50,"num_drafts":1,"pick_rate":1,"pct_7_plus":0}],
     "dual_class_data":[],"metadata":{"is_dual_class":false}}
    """.utf8)

    private var cacheURL: URL!

    override func setUp() {
        cacheURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("hero_stats.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: cacheURL.deletingLastPathComponent())
    }

    func testParseSkipsUnknownClasses() throws {
        let stats = try HSReplayHeroStatsFetcher.parse(sampleJSON)
        XCTAssertEqual(stats.map(\.heroClass), [.deathKnight, .demonHunter])
        XCTAssertEqual(stats[0].winRate, 53.49)
        XCTAssertEqual(stats[0].pickRate, 85.09)
    }

    func testFetchesOnceAndWritesToDisk() async throws {
        let fetcher = CountingFetcher()
        let source = HSReplayHeroStatsDataSource(fetcher: fetcher, cacheURL: cacheURL, now: { Date() })
        _ = try await source.stats()
        _ = try await source.stats()
        let count = await fetcher.count
        XCTAssertEqual(count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: cacheURL.path))
    }

    func testFreshDiskCacheSkipsNetwork() async throws {
        let first = HSReplayHeroStatsDataSource(fetcher: CountingFetcher(), cacheURL: cacheURL, now: { Date() })
        _ = try await first.stats()

        let fetcher = CountingFetcher()
        let later = Date().addingTimeInterval(23 * 3_600)
        let second = HSReplayHeroStatsDataSource(fetcher: fetcher, cacheURL: cacheURL, now: { later })
        let stats = try await second.stats()
        let count = await fetcher.count
        XCTAssertEqual(count, 0)
        XCTAssertEqual(stats[.mage]?.winRate, 44.72)
    }

    func testStaleDiskCacheRefetches() async throws {
        let first = HSReplayHeroStatsDataSource(fetcher: CountingFetcher(), cacheURL: cacheURL, now: { Date() })
        _ = try await first.stats()

        let fetcher = CountingFetcher()
        let later = Date().addingTimeInterval(25 * 3_600)
        let second = HSReplayHeroStatsDataSource(fetcher: fetcher, cacheURL: cacheURL, now: { later })
        _ = try await second.stats()
        let count = await fetcher.count
        XCTAssertEqual(count, 1)
    }

    func testFailedFetchIsNotRetriedImmediately() async throws {
        let fetcher = CountingFetcher(fails: true)
        let source = HSReplayHeroStatsDataSource(fetcher: fetcher, cacheURL: cacheURL, now: { Date() })
        _ = try? await source.stats()
        _ = try? await source.stats()
        let count = await fetcher.count
        XCTAssertEqual(count, 1)
    }
}

private struct StubHeroSource: HeroStatsDataSource {
    func stats() async throws -> [HeroClass: HeroStats] {
        Dictionary(uniqueKeysWithValues: HeroClass.allCases.map {
            ($0, HeroStats(heroClass: $0, winRate: 50, pickRate: 30, numDrafts: 100))
        })
    }
}

private actor CountingFetcher: HeroStatsFetcher {
    private(set) var count = 0
    private let fails: Bool

    init(fails: Bool = false) { self.fails = fails }

    func fetchStats() async throws -> [HeroStats] {
        count += 1
        if fails { throw CrawlerError.badResponse }
        return [HeroStats(heroClass: .mage, winRate: 44.72, pickRate: 29.83, numDrafts: 449)]
    }
}

final class HeroClassTests: XCTestCase {
    func testHeroCardIDMapping() {
        XCTAssertEqual(HeroClass(heroCardID: "HERO_04al_Uther"), .paladin)
        XCTAssertEqual(HeroClass(heroCardID: "HERO_08av_Jaina_hnv"), .mage)
        XCTAssertEqual(HeroClass(heroCardID: "HERO_05ad"), .hunter)
        XCTAssertNil(HeroClass(heroCardID: "BE_143"))
    }
}

final class DraftSummaryTests: XCTestCase {
    func testSummaryAveragesRatedCards() {
        var state = ArenaDraftState(deckID: "1", heroCardID: "HERO_04", mode: "DRAFTING")
        state.cards = [DraftedCard(cardID: "A", name: nil), DraftedCard(cardID: "B", name: nil)]
        let ratings = [CardRating(card: Card(id: "A", name: "A", hearthstoneClass: nil), score: 80, tier: .B)]
        let summary = DraftSummary.make(from: state, ratings: ratings)
        XCTAssertEqual(summary.label, "Paladin · 2/30 · Avg 80")
    }
}
