import XCTest
@testable import RTA

final class HearthArenaCrawlerTests: XCTestCase {
    func testParseIgnoresNewBadgeInName() async throws {
        let html = """
        <ol><li><dl class="card score_68"><dt class="any legendaries" data-card-image="https://cdn.heartharena.com/images/renders/enUS/BE_143.webp">Amitut, Keeper of Amitus
        <span class="new">New</span></dt><dd class="score score_68">68</dd></dl></li></ol>
        """
        let tabs = try await HearthArenaCrawler().parse(html: html)
        let ratings = try XCTUnwrap(tabs[HearthArenaCrawler.genericTab])
        XCTAssertEqual(ratings["Amitut, Keeper of Amitus"]?.score, 68)
        XCTAssertEqual(ratings["Amitut, Keeper of Amitus"]?.card.id, "BE_143")
        XCTAssertEqual(ratings.count, 1)
    }

    func testParseKeepsClassTabsSeparate() async throws {
        let card = { (score: Int) in
            """
            <dl class="card score_\(score)"><dt class="any commons" data-card-image="x/CORE_NEW1_020.webp">Wild Pyromancer</dt><dd class="score score_\(score)">\(score)</dd></dl>
            """
        }
        let html = """
        <section class="tab tierlist death-knight active" id="death-knight">\(card(61))</section>
        <section class="tab tierlist mage" id="mage">\(card(58))</section>
        <section class="tab tierlist any" id="any">\(card(58))</section>
        <section class="tab tierlist" id="change-log"></section>
        """
        let tabs = try await HearthArenaCrawler().parse(html: html)
        XCTAssertEqual(Set(tabs.keys), ["death-knight", "mage", "any"])
        XCTAssertEqual(tabs["death-knight"]?["Wild Pyromancer"]?.score, 61)
        XCTAssertEqual(tabs["mage"]?["Wild Pyromancer"]?.score, 58)
    }

    func testHeroClassTierListSlug() {
        XCTAssertEqual(HeroClass.deathKnight.tierListSlug, "death-knight")
        XCTAssertEqual(HeroClass.mage.tierListSlug, "mage")
    }
}
