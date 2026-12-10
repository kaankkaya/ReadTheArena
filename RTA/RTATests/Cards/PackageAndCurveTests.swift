import XCTest
@testable import RTA

final class PackageAndCurveTests: XCTestCase {
    func testParsesPackagesPerClass() throws {
        let json = Data("""
        {"data":{"PALADIN":[{"package_key_card_id":"TIME_EVENT_998","package_card_ids":["WON_052","SW_317","YOG_525"],"win_rate":47.96}],
                 "ALL":[{"package_key_card_id":"TIME_706","package_card_ids":["TIME_017"],"win_rate":null}]},
         "selected_params":[],"metadata":{}}
        """.utf8)
        let packages = try CardPackageSource.parse(json)
        let runi = try XCTUnwrap(packages["PALADIN"]?["TIME_EVENT_998"])
        XCTAssertEqual(runi.cardIDs, ["WON_052", "SW_317", "YOG_525"])
        XCTAssertEqual(runi.winRate, 47.96)
        XCTAssertNil(packages["ALL"]?["TIME_706"]?.winRate)
    }

    func testPackageAverageIgnoresUnrated() {
        let info = PackageInfo(cards: [
            PackageInfo.Entry(name: "A", cost: 4, rating: nil, tier: nil, label: nil),
            PackageInfo.Entry(name: "B", cost: 3, rating: 70, tier: .C, label: "70"),
            PackageInfo.Entry(name: "C", cost: 3, rating: 80, tier: .B, label: "80"),
        ], winRate: 48)
        XCTAssertEqual(info.averageScore, 75)
    }

    func testManaCurveBucketsAndTargets() {
        let curve = ManaCurve.make(costs: [0, 1, 2, 2, 3, 7, 9, 10, 4, 5], optionCosts: [2, 8])
        XCTAssertEqual(curve.counts, [2, 2, 1, 1, 1, 0, 3])
        XCTAssertEqual(curve.total, 10)
        XCTAssertEqual(curve.targets[1], 7.0 * 10 / 30, accuracy: 0.001)
        XCTAssertEqual(curve.highlighted, [2, 7])
        XCTAssertEqual(ManaCurve.label(for: 1), "≤1")
        XCTAssertEqual(ManaCurve.label(for: 7), "7+")
    }
}
