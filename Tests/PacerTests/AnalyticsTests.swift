import XCTest

/// Pace, speed, projections and the history rules they are built on.
final class AnalyticsTests: XCTestCase {
    /// 2027-01-15T08:00:00Z: a fixed clock keeps every test deterministic.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: TimeInterval = 3600

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func snap(at t: Date, session: Double? = nil, sessionReset: Date? = nil,
                      weekly: Double? = nil, weeklyReset: Date? = nil,
                      source: UsageSource = .accountEndpoint) -> UsageSnapshot {
        UsageSnapshot(observedAt: t, source: source,
                      fiveHour: session.map { LimitWindow(utilization: $0, resetsAt: sessionReset) },
                      sevenDay: weekly.map { LimitWindow(utilization: $0, resetsAt: weeklyReset) })
    }

    // MARK: Window analysis

    func testHalfwayThroughSessionAtHalfPace() throws {
        let reset = now.addingTimeInterval(2.5 * hour)           // window is 50% elapsed
        let latest = snap(at: now, session: 25, sessionReset: reset)
        let a = try XCTUnwrap(UsageAnalytics.analyze(kind: .session, latest: latest, history: []))
        XCTAssertEqual(try XCTUnwrap(a.elapsedFraction), 0.5, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(a.expectedPercentAtEvenPace), 50, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(a.paceRatio), 0.5, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(a.averageRatePerHour), 10, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(a.projectedAtReset), 50, accuracy: 1e-9)
        XCTAssertNil(a.projectedExhaustion, "at 10%/h it never reaches 100% before the reset")
        XCTAssertEqual(a.confidence, .windowAverage)
        XCTAssertEqual(a.remainingPercent, 75)
    }

    func testFastSessionProjectsExhaustionBeforeReset() throws {
        let reset = now.addingTimeInterval(2.5 * hour)
        let a = try XCTUnwrap(UsageAnalytics.analyze(kind: .session, latest: snap(at: now, session: 80, sessionReset: reset), history: []))
        XCTAssertEqual(try XCTUnwrap(a.averageRatePerHour), 32, accuracy: 1e-9)
        // 20% left at 32%/h = 37.5 minutes.
        XCTAssertEqual(try XCTUnwrap(a.projectedExhaustion).timeIntervalSince(now), 37.5 * 60, accuracy: 1)
    }

    func testTooEarlyInWindowGivesNoPace() throws {
        let reset = now.addingTimeInterval(4.9 * hour)           // only 6 minutes elapsed
        let a = try XCTUnwrap(UsageAnalytics.analyze(kind: .session, latest: snap(at: now, session: 5, sessionReset: reset), history: []))
        XCTAssertEqual(a.confidence, .insufficient)
        XCTAssertNil(a.paceRatio)
        XCTAssertNil(a.projectedAtReset)
    }

    func testNoActiveWindowReportsOnlyServerValue() throws {
        let past = snap(at: now, session: 0, sessionReset: now.addingTimeInterval(-60))
        let a = try XCTUnwrap(UsageAnalytics.analyze(kind: .session, latest: past, history: []))
        XCTAssertEqual(a.usedPercent, 0)
        XCTAssertNil(a.windowStart)
        XCTAssertEqual(a.confidence, .insufficient)

        let noReset = try XCTUnwrap(UsageAnalytics.analyze(kind: .session, latest: snap(at: now, session: 3), history: []))
        XCTAssertNil(noReset.elapsedFraction)
    }

    func testMissingWindowGivesNoAnalysis() {
        XCTAssertNil(UsageAnalytics.analyze(kind: .weekly, latest: snap(at: now, session: 10), history: []))
    }

    // MARK: Measured speed

    func testRecentRateIsLeastSquaresSlope() throws {
        let reset = now.addingTimeInterval(3 * hour)
        // 10%/h over the last hour, sampled every 20 minutes.
        let history = [0.0, 20, 40].map { m in
            snap(at: now.addingTimeInterval(-hour + m * 60), session: 30 + m / 6, sessionReset: reset)
        }
        let latest = snap(at: now, session: 40, sessionReset: reset)
        let a = try XCTUnwrap(UsageAnalytics.analyze(kind: .session, latest: latest, history: history))
        XCTAssertEqual(try XCTUnwrap(a.recentRatePerHour), 10, accuracy: 1e-6)
        XCTAssertEqual(a.confidence, .measured)
        XCTAssertEqual(a.recentRateBasis, "4 samples over the last 1h")
    }

    func testRecentRateIgnoresSamplesFromAnotherWindow() {
        let reset = now.addingTimeInterval(3 * hour)
        let stray = now.addingTimeInterval(200_000_000)           // e.g. a bogus reading with a far-future reset
        let history = [
            snap(at: now.addingTimeInterval(-50 * 60), session: 12, sessionReset: stray),
            snap(at: now.addingTimeInterval(-40 * 60), session: 30, sessionReset: reset),
            snap(at: now.addingTimeInterval(-30 * 60), session: 12, sessionReset: stray),
        ]
        let latest = snap(at: now, session: 35, sessionReset: reset)
        XCTAssertNil(UsageAnalytics.recentRate(kind: .session, reset: reset, latest: latest, history: history),
                     "only 2 samples belong to this window, so no measured speed")
    }

    func testRecentRateNeverNegative() throws {
        let reset = now.addingTimeInterval(3 * hour)
        let history = [60.0, 40, 20].enumerated().map { i, v in
            snap(at: now.addingTimeInterval(-hour + Double(i) * 20 * 60), session: v, sessionReset: reset)
        }
        let rate = try XCTUnwrap(UsageAnalytics.recentRate(kind: .session, reset: reset,
                                                           latest: snap(at: now, session: 10, sessionReset: reset), history: history))
        XCTAssertEqual(rate.0, 0)
    }

    // MARK: Daily estimates

    func testDailyUsageSumsIncreasesPerDay() throws {
        let reset = now.addingTimeInterval(4 * 86400)
        let day1 = utc.startOfDay(for: now).addingTimeInterval(-86400)
        let day2 = utc.startOfDay(for: now)
        let history = [
            snap(at: day1.addingTimeInterval(9 * hour), weekly: 10, weeklyReset: reset),
            snap(at: day1.addingTimeInterval(10 * hour), weekly: 14, weeklyReset: reset),
            snap(at: day1.addingTimeInterval(11 * hour), weekly: 13, weeklyReset: reset),   // server rounding dip: ignored
            snap(at: day2.addingTimeInterval(1 * hour), weekly: 20, weeklyReset: reset),
        ]
        let daily = UsageAnalytics.dailyUsage(history: history, calendar: utc)
        XCTAssertEqual(daily.map(\.day), [day1, day2])
        XCTAssertEqual(daily[0].consumedPercent, 4, accuracy: 1e-9)
        XCTAssertEqual(daily[1].consumedPercent, 7, accuracy: 1e-9)
        XCTAssertTrue(daily[1].hasGaps, "14 hours without observations crossing midnight")
        XCTAssertFalse(daily[0].hasGaps)
    }

    func testDailyUsageAcrossWeeklyReset() throws {
        let oldReset = now.addingTimeInterval(-hour)
        let newReset = oldReset.addingTimeInterval(7 * 86400)
        let history = [
            snap(at: now.addingTimeInterval(-2 * hour), weekly: 90, weeklyReset: oldReset),
            snap(at: now, weekly: 5, weeklyReset: newReset),
        ]
        let daily = UsageAnalytics.dailyUsage(history: history, calendar: utc)
        XCTAssertEqual(try XCTUnwrap(daily.last).consumedPercent, 5, accuracy: 1e-9,
                       "after a reset, everything used in the new window counts")
    }

    func testLastDaysFillsMissingDaysWithZero() {
        let days = UsageAnalytics.lastDays(7, from: [], now: now, calendar: utc)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.last?.day, utc.startOfDay(for: now))
        XCTAssertTrue(days.allSatisfy { $0.consumedPercent == 0 })
    }

    func testThinKeepsEndpointsAndLimit() {
        let pts = (0..<1000).map { SeriesPoint(date: now.addingTimeInterval(Double($0)), value: Double($0)) }
        let thinned = UsageAnalytics.thin(pts, max: 200)
        XCTAssertEqual(thinned.count, 200)
        XCTAssertEqual(thinned.first, pts.first)
        XCTAssertEqual(thinned.last, pts.last)
        XCTAssertEqual(UsageAnalytics.thin(Array(pts.prefix(10)), max: 200).count, 10)
    }

    // MARK: History policy

    func testHistoryDropsDuplicatesAndOldEntries() {
        let old = snap(at: now.addingTimeInterval(-40 * 86400), session: 1)
        let a = snap(at: now.addingTimeInterval(-60), session: 5)
        var h = HistoryPolicy.appending(a, to: [old], now: now)
        XCTAssertEqual(h, [a], "entries older than 35 days are dropped")
        h = HistoryPolicy.appending(snap(at: a.observedAt.addingTimeInterval(0.5), session: 9), to: h, now: now)
        XCTAssertEqual(h, [a], "same timestamp is ignored")
    }

    func testHistoryCollapsesRunsOfIdenticalValues() {
        let t0 = now.addingTimeInterval(-10 * 60)
        var h = [snap(at: t0, session: 20), snap(at: t0.addingTimeInterval(120), session: 20)]
        let latest = snap(at: t0.addingTimeInterval(240), session: 20)
        h = HistoryPolicy.appending(latest, to: h, now: now)
        XCTAssertEqual(h.count, 2)
        XCTAssertEqual(h.last?.observedAt, latest.observedAt, "the run keeps its first and latest observation")
    }

    func testHistoryInsertsOutOfOrderSnapshotSorted() {
        let a = snap(at: now.addingTimeInterval(-300), session: 1)
        let c = snap(at: now.addingTimeInterval(-100), session: 3)
        let b = snap(at: now.addingTimeInterval(-200), session: 2)
        let h = HistoryPolicy.appending(b, to: [a, c], now: now)
        XCTAssertEqual(h.map(\.observedAt), [a, b, c].map(\.observedAt))
    }

    // MARK: Full state

    func testBuildStateProducesAnalysisAndAdvice() throws {
        let latest = snap(at: now, session: 25, sessionReset: now.addingTimeInterval(2.5 * hour),
                          weekly: 30, weeklyReset: now.addingTimeInterval(3.5 * 86400))
        let state = UsageAnalytics.buildState(latest: latest, history: [latest], previous: .empty, now: now)
        XCTAssertEqual(state.latest, latest)
        XCTAssertNotNil(state.session)
        XCTAssertEqual(try XCTUnwrap(state.weekly?.paceRatio), 0.6, accuracy: 1e-9)
        XCTAssertEqual(state.daily.count, 7)
        XCTAssertFalse(state.recommendations.isEmpty)
    }

    func testStateRoundTripsThroughStorageFormat() throws {
        let latest = snap(at: now, session: 25, sessionReset: now.addingTimeInterval(hour), weekly: 30, weeklyReset: now.addingTimeInterval(86400))
        var state = UsageAnalytics.buildState(latest: latest, history: [latest], previous: .empty, now: now)
        state.status = .rateLimited(retryAt: now)
        let data = try SharedStore.encoder.encode(state)
        XCTAssertEqual(try SharedStore.decoder.decode(PulseState.self, from: data), state)
    }

    // MARK: Card details

    private func pts(_ values: [(TimeInterval, Double)]) -> [SeriesPoint] {
        values.map { SeriesPoint(date: now.addingTimeInterval($0.0), value: $0.1) }
    }

    func testChangeOverLastHour() throws {
        let series = pts([(-2 * hour, 10), (-1.2 * hour, 30), (-0.5 * hour, 34), (0, 36)])
        XCTAssertEqual(try XCTUnwrap(UsageAnalytics.change(in: series, over: hour, now: now)), 6, accuracy: 1e-9)
    }

    func testChangeIsNilAcrossReset() {
        let series = pts([(-1.5 * hour, 80), (-0.5 * hour, 2), (0, 6)])
        XCTAssertNil(UsageAnalytics.change(in: series, over: hour, now: now))
    }

    func testChangeIsNilWithoutOldEnoughSample() {
        XCTAssertNil(UsageAnalytics.change(in: pts([(-0.5 * hour, 4), (0, 6)]), over: hour, now: now))
        XCTAssertNil(UsageAnalytics.change(in: pts([(-5 * hour, 4), (0, 6)]), over: hour, now: now),
                     "a sample from five hours ago says nothing about the last hour")
    }

    func testLevelBucketsKeepHighestValue() {
        let series = pts([(-3.5 * hour, 5), (-3.2 * hour, 9), (-0.5 * hour, 40), (-10 * hour, 99)])
        let b = UsageAnalytics.levelBuckets(series, from: now.addingTimeInterval(-4 * hour), to: now, count: 4)
        XCTAssertEqual(b, [9, 0, 0, 40])
    }

    func testIncreaseBucketsCountResetAsNewValue() {
        let series = pts([(-3.5 * hour, 50), (-2.5 * hour, 56), (-1.5 * hour, 3), (-0.5 * hour, 5)])
        let b = UsageAnalytics.increaseBuckets(series, from: now.addingTimeInterval(-4 * hour), to: now, count: 4)
        XCTAssertEqual(b, [0, 6, 3, 2])
    }

    func testBucketsHandleEmptyRange() {
        XCTAssertEqual(UsageAnalytics.levelBuckets(pts([(0, 1)]), from: now, to: now, count: 4), [])
        XCTAssertEqual(UsageAnalytics.increaseBuckets([], from: now.addingTimeInterval(-hour), to: now, count: 0), [])
    }
}
