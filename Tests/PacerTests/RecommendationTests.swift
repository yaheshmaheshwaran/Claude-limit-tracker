import XCTest

/// The advice shown in the menu bar, dashboard and widgets.
final class RecommendationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: TimeInterval = 3600

    private func analysis(_ kind: WindowKind, used: Double, elapsedFraction: Double,
                          history: [UsageSnapshot] = []) -> WindowAnalysis {
        let reset = now.addingTimeInterval((1 - elapsedFraction) * kind.duration)
        let window = LimitWindow(utilization: used, resetsAt: reset)
        let latest = UsageSnapshot(observedAt: now, source: .accountEndpoint,
                                   fiveHour: kind == .session ? window : nil,
                                   sevenDay: kind == .weekly ? window : nil)
        return UsageAnalytics.analyze(kind: kind, latest: latest, history: history)!
    }

    private func ids(_ recs: [Recommendation]) -> [String] { recs.map(\.id) }

    func testWaitsForDataWhenNothingObserved() {
        XCTAssertEqual(ids(RecommendationEngine.evaluate(session: nil, weekly: nil, today: nil, now: now)), ["no-data"])
    }

    func testSessionLimitReachedIsCriticalAndFirst() {
        let recs = RecommendationEngine.evaluate(session: analysis(.session, used: 100, elapsedFraction: 0.6),
                                                 weekly: analysis(.weekly, used: 30, elapsedFraction: 0.5),
                                                 today: nil, now: now)
        XCTAssertEqual(recs.first?.id, "session-exhausted")
        XCTAssertEqual(recs.first?.severity, .critical)
    }

    func testResultsAreSortedBySeverity() {
        let recs = RecommendationEngine.evaluate(session: analysis(.session, used: 100, elapsedFraction: 0.6),
                                                 weekly: analysis(.weekly, used: 30, elapsedFraction: 0.5),
                                                 today: nil, now: now)
        XCTAssertEqual(recs.map(\.severity), recs.map(\.severity).sorted(by: >))
    }

    func testBalancedWeek() {
        let recs = RecommendationEngine.weeklyRules(analysis(.weekly, used: 48, elapsedFraction: 0.5), today: nil, now: now)
        XCTAssertEqual(ids(recs), ["weekly-balanced"])
        XCTAssertEqual(recs.first?.severity, .positive)
    }

    func testHeadroomWhenWellUnderPace() {
        let recs = RecommendationEngine.weeklyRules(analysis(.weekly, used: 20, elapsedFraction: 0.5), today: nil, now: now)
        XCTAssertEqual(ids(recs), ["weekly-headroom"])
    }

    func testSlightlyFastWeekIsAWarningNotCritical() {
        // 1.1× even pace runs out about 15 h before the reset: warning, not critical.
        let recs = RecommendationEngine.weeklyRules(analysis(.weekly, used: 55, elapsedFraction: 0.5), today: nil, now: now)
        XCTAssertEqual(ids(recs), ["weekly-exhaust"])
        XCTAssertEqual(recs.first?.severity, .warning)
    }

    func testWeekThatRunsOutBeforeResetIsWarned() {
        let recs = RecommendationEngine.weeklyRules(analysis(.weekly, used: 80, elapsedFraction: 0.5), today: nil, now: now)
        XCTAssertEqual(recs.first?.id, "weekly-exhaust")
        XCTAssertEqual(recs.first?.severity, .critical, "1.6× even pace is critical")
    }

    func testEarlyWeekSaysNotEnoughData() {
        let recs = RecommendationEngine.weeklyRules(analysis(.weekly, used: 2, elapsedFraction: 0.02), today: nil, now: now)
        XCTAssertEqual(ids(recs), ["weekly-insufficient"])
    }

    func testSessionWarningNeedsMeasuredSpeed() {
        // Window average alone (no recent samples) must not trigger the "save your progress" warning.
        let unmeasured = analysis(.session, used: 70, elapsedFraction: 0.5)
        XCTAssertFalse(ids(RecommendationEngine.sessionRules(unmeasured, now: now)).contains("session-exhaust-soon"))

        // Measured 60%/h with 30% left: about 30 minutes to the limit.
        let reset = now.addingTimeInterval(2.5 * hour)
        let history = [0.0, 10, 20].map { m in
            UsageSnapshot(observedAt: now.addingTimeInterval(-30 * 60 + m * 60), source: .accountEndpoint,
                          fiveHour: LimitWindow(utilization: 40 + m, resetsAt: reset))
        }
        let measured = analysis(.session, used: 70, elapsedFraction: 0.5, history: history)
        XCTAssertEqual(measured.confidence, .measured)
        XCTAssertEqual(ids(RecommendationEngine.sessionRules(measured, now: now)), ["session-exhaust-soon"])
    }

    func testHighSessionNearResetSuggestsSaving() {
        // 90% used, 12 minutes to the reset, no measured speed.
        let recs = RecommendationEngine.sessionRules(analysis(.session, used: 90, elapsedFraction: 0.96), now: now)
        XCTAssertEqual(ids(recs), ["session-high", "session-reset-soon"])
    }

    func testEveryRecommendationExplainsItsBasis() {
        let cases: [(WindowAnalysis?, WindowAnalysis?)] = [
            (analysis(.session, used: 100, elapsedFraction: 0.5), nil),
            (nil, analysis(.weekly, used: 80, elapsedFraction: 0.5)),
            (nil, analysis(.weekly, used: 20, elapsedFraction: 0.5)),
            (nil, nil),
        ]
        for (s, w) in cases {
            for r in RecommendationEngine.evaluate(session: s, weekly: w, today: nil, now: now) {
                XCTAssertFalse(r.basis.isEmpty, r.id)
                XCTAssertFalse(r.title.isEmpty, r.id)
            }
        }
    }
}
