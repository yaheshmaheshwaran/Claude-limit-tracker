import XCTest

/// Text shown to users for durations, percentages and speeds.
final class FormattingTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDuration() {
        XCTAssertEqual(Formatting.duration(0), "0s")
        XCTAssertEqual(Formatting.duration(-5), "0s")
        XCTAssertEqual(Formatting.duration(45), "45s")
        XCTAssertEqual(Formatting.duration(60), "1m")
        XCTAssertEqual(Formatting.duration(3600), "1h")
        XCTAssertEqual(Formatting.duration(3660), "1h 1m")
        XCTAssertEqual(Formatting.duration(86400), "1d")
        XCTAssertEqual(Formatting.duration(90000), "1d 1h")
    }

    func testPercent() {
        XCTAssertEqual(Formatting.percent(42.4), "42%")
        XCTAssertEqual(Formatting.percent(42.46, digits: 1), "42.5%")
        XCTAssertEqual(Formatting.percent(nil), "—")
        XCTAssertEqual(Formatting.percent(.nan), "—")
        XCTAssertEqual(Formatting.percent(.infinity), "—")
    }

    func testCountdownAndAgo() {
        XCTAssertEqual(Formatting.countdown(to: now.addingTimeInterval(5400), now: now), "1h 30m")
        XCTAssertEqual(Formatting.countdown(to: now.addingTimeInterval(-1), now: now), "now")
        XCTAssertEqual(Formatting.countdown(to: nil, now: now), "—")
        XCTAssertEqual(Formatting.ago(now.addingTimeInterval(-10), now: now), "just now")
        XCTAssertEqual(Formatting.ago(now.addingTimeInterval(-600), now: now), "10m ago")
        XCTAssertEqual(Formatting.ago(nil, now: now), "never")
    }

    func testRates() {
        XCTAssertEqual(Formatting.ratePerHour(2.345), "2.3%/h")
        XCTAssertEqual(Formatting.ratePerHour(12.6), "13%/h")
        XCTAssertEqual(Formatting.ratePerHour(nil), "—")
        XCTAssertEqual(Formatting.ratePerDay(0.25), "6.0%/day")
        XCTAssertEqual(Formatting.ratePerDay(1), "24%/day")
    }
}
