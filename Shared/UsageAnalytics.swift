import Foundation

/// Derives pace, speed and projections from server-reported snapshots.
/// All outputs are arithmetic on observed values; nothing is assumed about
/// limits other than the window lengths (5 hours, 7 days).
enum UsageAnalytics {

    // MARK: Window analysis

    static func analyze(kind: WindowKind, latest: UsageSnapshot, history: [UsageSnapshot]) -> WindowAnalysis? {
        guard let window = window(kind, of: latest) else { return nil }
        let now = latest.observedAt
        var a = WindowAnalysis(kind: kind,
                               usedPercent: window.utilization,
                               resetsAt: window.resetsAt,
                               observedAt: now,
                               confidence: .insufficient)

        guard let reset = window.resetsAt, reset > now else {
            // No active window (e.g. no messages in the last 5 hours): nothing to project.
            return a
        }
        let start = reset.addingTimeInterval(-kind.duration)
        let elapsed = max(0, now.timeIntervalSince(start))
        let fraction = min(1, elapsed / kind.duration)
        a.windowStart = start
        a.elapsedFraction = fraction
        a.expectedPercentAtEvenPace = fraction * 100

        let minElapsed: Double = (kind == .session) ? 0.10 : 0.05   // 30 min / ~8.4 h
        if fraction >= minElapsed {
            a.paceRatio = window.utilization / max(fraction * 100, 0.0001)
            a.averageRatePerHour = window.utilization / (elapsed / 3600)
            a.confidence = .windowAverage
        }

        if let measured = recentRate(kind: kind, reset: reset, latest: latest, history: history) {
            a.recentRatePerHour = measured.0
            a.recentRateBasis = measured.1
            a.confidence = .measured
        }

        if a.confidence != .insufficient, let rate = a.projectionRatePerHour {
            let hoursLeft = reset.timeIntervalSince(now) / 3600
            a.projectedAtReset = window.utilization + rate * hoursLeft
            if rate > 0.0001, window.utilization < 100 {
                let hoursToFull = (100 - window.utilization) / rate
                let when = now.addingTimeInterval(hoursToFull * 3600)
                if when < reset { a.projectedExhaustion = when }
            }
        }
        return a
    }

    static func window(_ kind: WindowKind, of s: UsageSnapshot) -> LimitWindow? {
        kind == .session ? s.fiveHour : s.sevenDay
    }

    /// Slope of utilisation over recent samples belonging to the same window.
    static func recentRate(kind: WindowKind, reset: Date, latest: UsageSnapshot,
                           history: [UsageSnapshot]) -> (Double, String)? {
        let lookback: TimeInterval = (kind == .session) ? 90 * 60 : 24 * 3600
        let minSpan: TimeInterval = (kind == .session) ? 15 * 60 : 3 * 3600
        let now = latest.observedAt
        let samples = (history + [latest])
            .filter { now.timeIntervalSince($0.observedAt) <= lookback && $0.observedAt <= now }
            .compactMap { s -> (Date, Double)? in
                guard let w = window(kind, of: s), let r = w.resetsAt,
                      abs(r.timeIntervalSince(reset)) < 120 else { return nil }
                return (s.observedAt, w.utilization)
            }
            .sorted { $0.0 < $1.0 }
        guard samples.count >= 3, let first = samples.first, let last = samples.last else { return nil }
        let span = last.0.timeIntervalSince(first.0)
        guard span >= minSpan else { return nil }

        // Least-squares slope (percent per hour), clamped at zero.
        let xs = samples.map { $0.0.timeIntervalSince(first.0) / 3600 }
        let ys = samples.map { $0.1 }
        let n = Double(samples.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        var num = 0.0, den = 0.0
        for i in 0..<samples.count { num += (xs[i] - mx) * (ys[i] - my); den += (xs[i] - mx) * (xs[i] - mx) }
        guard den > 0 else { return nil }
        let slope = max(0, num / den)
        let spanText = Formatting.duration(span)
        return (slope, "\(samples.count) samples over the last \(spanText)")
    }

    // MARK: Daily estimates

    /// Attributes observed increases in weekly utilisation to local days.
    static func dailyUsage(history: [UsageSnapshot], calendar: Calendar = .current) -> [DailyUsage] {
        let weekly = history.compactMap { s -> (Date, LimitWindow)? in
            guard let w = s.sevenDay else { return nil }
            return (s.observedAt, w)
        }.sorted { $0.0 < $1.0 }
        guard weekly.count >= 2 else { return [] }

        var byDay: [Date: DailyUsage] = [:]
        for i in 1..<weekly.count {
            let (t0, a) = weekly[i - 1]
            let (t1, b) = weekly[i]
            let sameWindow: Bool = {
                guard let ra = a.resetsAt, let rb = b.resetsAt else { return b.utilization >= a.utilization }
                return abs(ra.timeIntervalSince(rb)) < 120
            }()
            // Within a window: increase since the previous sample.
            // Across a reset: everything used since the new window began.
            let delta = sameWindow ? max(0, b.utilization - a.utilization) : max(0, b.utilization)
            let day = calendar.startOfDay(for: t1)
            var d = byDay[day] ?? DailyUsage(day: day, consumedPercent: 0, samples: 0, hasGaps: false)
            d.consumedPercent += delta
            d.samples += 1
            let gap = t1.timeIntervalSince(t0)
            if gap > 3 * 3600 && delta > 0 && !calendar.isDate(t0, inSameDayAs: t1) { d.hasGaps = true }
            if gap > 6 * 3600 && delta > 0 { d.hasGaps = true }
            byDay[day] = d
        }
        return byDay.values.sorted { $0.day < $1.day }
    }

    static func today(history: [UsageSnapshot], latest: UsageSnapshot?, now: Date = Date(),
                      calendar: Calendar = .current) -> TodayEstimate? {
        guard let latest, latest.sevenDay != nil else { return nil }
        let all = (history.contains(latest) ? history : history + [latest]).sorted { $0.observedAt < $1.observedAt }
        let dayStart = calendar.startOfDay(for: now)
        let daily = dailyUsage(history: all, calendar: calendar)
        let todayEntry = daily.first { $0.day == dayStart }

        // Weekly % remaining at the start of today: last observation before today,
        // or the first one today if Pulse started today.
        let before = all.last { $0.observedAt < dayStart && $0.sevenDay != nil }
        let firstToday = all.first { $0.observedAt >= dayStart && $0.sevenDay != nil }
        var budget: Double?
        if let base = (before ?? firstToday)?.sevenDay, let reset = latest.sevenDay?.resetsAt {
            let sameWindow = base.resetsAt.map { abs($0.timeIntervalSince(reset)) < 120 } ?? false
            let usedAtStart = sameWindow ? base.utilization : 0
            let daysLeft = max(1, reset.timeIntervalSince(dayStart) / 86400)
            budget = max(0, 100 - usedAtStart) / daysLeft
        }
        return TodayEstimate(consumedPercent: todayEntry?.consumedPercent ?? 0,
                             evenPaceBudgetPercent: budget,
                             hasGaps: todayEntry?.hasGaps ?? (before == nil && firstToday != nil && firstToday!.observedAt.timeIntervalSince(dayStart) > 3600),
                             samples: todayEntry?.samples ?? 0)
    }

    /// Last-seven-days list with zero entries for days without activity.
    static func lastDays(_ n: Int, from daily: [DailyUsage], now: Date = Date(),
                         calendar: Calendar = .current) -> [DailyUsage] {
        let today = calendar.startOfDay(for: now)
        return (0..<n).reversed().compactMap { offset -> DailyUsage? in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return daily.first { $0.day == day } ?? DailyUsage(day: day, consumedPercent: 0, samples: 0, hasGaps: false)
        }
    }

    static func series(_ kind: WindowKind, history: [UsageSnapshot], since: Date) -> [SeriesPoint] {
        history.filter { $0.observedAt >= since }.compactMap { s in
            window(kind, of: s).map { SeriesPoint(date: s.observedAt, value: $0.utilization) }
        }
    }

    // MARK: Full state

    static func buildState(latest: UsageSnapshot?, history: [UsageSnapshot], previous: PulseState,
                           now: Date = Date()) -> PulseState {
        var s = previous
        s.latest = latest
        guard let latest else { return s }
        s.session = analyze(kind: .session, latest: latest, history: history)
        s.weekly = analyze(kind: .weekly, latest: latest, history: history)
        let daily = dailyUsage(history: history)
        s.daily = lastDays(7, from: daily, now: now)
        s.today = today(history: history, latest: latest, now: now)
        s.weeklySeries = thin(series(.weekly, history: history, since: now.addingTimeInterval(-7 * 86400)), max: 200)
        s.sessionSeries = thin(series(.session, history: history, since: now.addingTimeInterval(-24 * 3600)), max: 150)
        s.recommendations = RecommendationEngine.evaluate(session: s.session, weekly: s.weekly,
                                                          today: s.today, now: now)
        return s
    }

    /// Keeps charts and the widget payload small.
    static func thin(_ pts: [SeriesPoint], max: Int) -> [SeriesPoint] {
        guard pts.count > max, max > 1 else { return pts }
        let step = Double(pts.count - 1) / Double(max - 1)
        return (0..<max).map { pts[Int((Double($0) * step).rounded())] }
    }

    // MARK: Card details (recent change and sparklines)

    /// How much the value rose over the last `interval`: the latest value minus the last one
    /// observed at or before the interval's start. Nil when there is no sample from then
    /// (none, or only one more than twice as old), or when the window reset in between,
    /// because a value from the previous window is not comparable.
    static func change(in pts: [SeriesPoint], over interval: TimeInterval, now: Date) -> Double? {
        let start = now.addingTimeInterval(-interval)
        guard let last = pts.last(where: { $0.date <= now }),
              let base = pts.last(where: { $0.date <= start }),
              base.date >= start.addingTimeInterval(-interval) else { return nil }
        let span = pts.filter { $0.date >= base.date && $0.date <= last.date }
        for (a, b) in zip(span, span.dropFirst()) where b.value < a.value - 0.5 { return nil }
        return last.value - base.value
    }

    /// The highest value in each of `count` equal time buckets from `from` to `to`; 0 where empty.
    static func levelBuckets(_ pts: [SeriesPoint], from: Date, to: Date, count: Int) -> [Double] {
        guard count > 0, to > from else { return [] }
        var out = [Double](repeating: 0, count: count)
        for p in pts {
            guard let i = bucket(p.date, from: from, to: to, count: count) else { continue }
            out[i] = max(out[i], p.value)
        }
        return out
    }

    /// The sum of increases in each of `count` equal time buckets. After a reset (the value
    /// falls), the new value counts as the increase, as in `dailyUsage`.
    static func increaseBuckets(_ pts: [SeriesPoint], from: Date, to: Date, count: Int) -> [Double] {
        guard count > 0, to > from else { return [] }
        var out = [Double](repeating: 0, count: count)
        let sorted = pts.sorted { $0.date < $1.date }
        for (a, b) in zip(sorted, sorted.dropFirst()) {
            guard let i = bucket(b.date, from: from, to: to, count: count) else { continue }
            out[i] += b.value >= a.value ? b.value - a.value : b.value
        }
        return out
    }

    private static func bucket(_ t: Date, from: Date, to: Date, count: Int) -> Int? {
        guard t >= from, t <= to else { return nil }
        let f = t.timeIntervalSince(from) / to.timeIntervalSince(from)
        return min(count - 1, Int(f * Double(count)))
    }
}

extension PulseState {
    /// Session % gained in the last hour ("+6" beside the big number).
    func sessionChangeLastHour(now: Date = Date()) -> Double? {
        UsageAnalytics.change(in: sessionSeries, over: 3600, now: now)
    }

    /// Weekly % gained in the last hour; shown on the Today card.
    func weeklyChangeLastHour(now: Date = Date()) -> Double? {
        UsageAnalytics.change(in: weeklySeries, over: 3600, now: now)
    }

    /// Session level over the last 24 hours, in 18 buckets (tick sparkline).
    func sessionSparkline(now: Date = Date()) -> [Double] {
        UsageAnalytics.levelBuckets(sessionSeries, from: now.addingTimeInterval(-24 * 3600), to: now, count: 18)
    }

    /// Weekly % used on each of the last seven days (wave sparkline).
    var dailySparkline: [Double] { daily.map(\.consumedPercent) }

    /// Weekly % used in each part of today so far (wave sparkline on the Today card).
    func todaySparkline(now: Date = Date(), calendar: Calendar = .current) -> [Double] {
        let start = calendar.startOfDay(for: now)
        guard now.timeIntervalSince(start) >= 3600 else { return [] }
        return UsageAnalytics.increaseBuckets(weeklySeries, from: start, to: now, count: 12)
    }
}
