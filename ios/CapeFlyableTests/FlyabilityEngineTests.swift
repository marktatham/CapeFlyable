import XCTest
@testable import CapeFlyable

final class FlyabilityEngineTests: XCTestCase {
    let engine = FlyabilityEngine()
    let rules = SiteRules(acceptedDirections: [.W, .NW], minWindKmh: 8, maxWindKmh: 20, maxGustKmh: 25,
                          startHour: 10, endHour: 16, minFlyableHours: 4, requiredConsecutiveDays: 2)

    private func hour(_ date: Date, wind: Double, gust: Double? = nil, dir: Double = 270, rain: Double = 0) -> HourForecast {
        HourForecast(time: date, windKmh: wind, gustKmh: gust ?? wind + 4, directionDeg: dir,
                     rainProbability: rain, temperatureC: 25, dewPointC: 10, cloudCover: 20, cape: 300)
    }

    private func day(_ offset: Int, wind: Double, dir: Double = 270) -> [HourForecast] {
        let start = engine.calendar.date(byAdding: .day, value: offset,
                                         to: engine.calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)))!
        return (0..<24).map { h in hour(start.addingTimeInterval(Double(h) * 3600), wind: wind, dir: dir) }
    }

    func testHourInsideRulesIsFlyable() {
        XCTAssertEqual(engine.assess(hour: hour(.now, wind: 14), rules: rules).verdict, .flyable)
    }

    func testSlightlyTooStrongIsMarginal() {
        XCTAssertEqual(engine.assess(hour: hour(.now, wind: 22), rules: rules).verdict, .marginal)
    }

    func testWayTooStrongIsNo() {
        XCTAssertEqual(engine.assess(hour: hour(.now, wind: 35, gust: 45), rules: rules).verdict, .no)
    }

    func testWrongDirectionIsNo() {
        XCTAssertEqual(engine.assess(hour: hour(.now, wind: 14, dir: 135), rules: rules).verdict, .no)
    }

    func testAdjacentDirectionIsMarginal() {
        // SW (225) is next to W (270)
        XCTAssertEqual(engine.assess(hour: hour(.now, wind: 14, dir: 225), rules: rules).verdict, .marginal)
    }

    func testDirectionWrapsAroundNorth() {
        let northRules = SiteRules(acceptedDirections: [.N], minWindKmh: 5, maxWindKmh: 20, maxGustKmh: 25)
        XCTAssertEqual(engine.assess(hour: hour(.now, wind: 10, dir: 355), rules: northRules).verdict, .flyable)
    }

    func testTripNeedsConsecutiveDays() {
        let hours = day(0, wind: 14) + day(1, wind: 40) + day(2, wind: 14) + day(3, wind: 14)
        let days = engine.assessDays(hours: hours, rules: rules, gridElevationM: 0)
        let trips = engine.tripWindows(days: days, required: 2)
        XCTAssertEqual(trips.count, 1)
        XCTAssertEqual(trips.first?.days, 2)
    }

    func testBuildingStatusWhenOneDayShort() {
        var threeDay = rules
        threeDay.requiredConsecutiveDays = 3
        let hours = day(0, wind: 14) + day(1, wind: 14) + day(2, wind: 40)
        let days = engine.assessDays(hours: hours, rules: threeDay, gridElevationM: 0)
        XCTAssertEqual(engine.status(days: days, rules: threeDay), .building(have: 2, need: 3))
    }

    func testCloudbaseEstimate() {
        // 15 °C spread × 125 m + 100 m grid
        XCTAssertEqual(hour(.now, wind: 10).cloudbaseM(gridElevationM: 100), 1975, accuracy: 0.1)
    }
}
