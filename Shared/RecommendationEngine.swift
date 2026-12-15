import Foundation

/// Rule-based advice. Every rule fires only on measured values and states the
/// numbers it used; when data is insufficient the engine says so instead of warning.
enum RecommendationEngine {

    static func evaluate(session: WindowAnalysis?, weekly: WindowAnalysis?,
                         today: TodayEstimate?, now: Date = Date()) -> [Recommendation] {
        var recs: [Recommendation] = []
        if let session { recs += sessionRules(session, now: now) }
        if let weekly { recs += weeklyRules(weekly, today: today, now: now) }
        if session == nil && weekly == nil {
            recs.append(.init(id: "no-data", severity: .info,
                              title: "Waiting for usage data",
                              detail: "Pacer will show advice once the server has reported your limits.",
                              basis: "No observations yet."))
        }
        // Highest severity first; stable within a severity.
        return recs.enumerated()
            .sorted { $0.element.severity != $1.element.severity ? $0.element.severity > $1.element.severity : $0.offset < $1.offset }
            .map(\.element)
    }

    // MARK: Session (5-hour)

    static func sessionRules(_ s: WindowAnalysis, now: Date) -> [Recommendation] {
        var out: [Recommendation] = []
        let used = s.usedPercent
        guard let reset = s.resetsAt, reset > now else {
            if used <= 0.5 {
                out.append(.init(id: "session-idle", severity: .info,
                                 title: "No active session window",
                                 detail: "A new 5-hour window starts with your next message.",
                                 basis: "Server reports \(Formatting.percent(used)) used and no active reset time."))
            }
            return out
        }
        let resetText = Formatting.resetTime(reset, now: now)
        let minutesLeft = reset.timeIntervalSince(now) / 60

        if used >= 99.5 {
            out.append(.init(id: "session-exhausted", severity: .critical,
                             title: "Session limit reached",
                             detail: "Your 5-hour allowance is used up. It resets at \(resetText) (in \(Formatting.countdown(to: reset, now: now))).",
                             basis: "Server reports \(Formatting.percent(used)) of the session used."))
            return out
        }

        if let exhaust = s.projectedExhaustion, s.confidence == .measured {
            let mins = exhaust.timeIntervalSince(now) / 60
            if mins <= 45 {
                out.append(.init(id: "session-exhaust-soon", severity: .warning,
                                 title: "Session limit approaching — save your progress",
                                 detail: "At your current pace you'll reach the session limit in about \(Formatting.duration(mins * 60)), before the \(resetText) reset. Commit or save your development progress now.",
                                 basis: "\(Formatting.percent(used)) used; measured speed \(Formatting.ratePerHour(s.recentRatePerHour)) (\(s.recentRateBasis ?? "recent samples"))."))
            }
        } else if used >= 85 {
            out.append(.init(id: "session-high", severity: .caution,
                             title: "Session nearly used",
                             detail: "\(Formatting.percent(100 - used)) of this 5-hour window remains until \(resetText).",
                             basis: "Server reports \(Formatting.percent(used)) used."))
        }

        if minutesLeft <= 15 && used >= 80 && !out.contains(where: { $0.id == "session-exhaust-soon" }) {
            out.append(.init(id: "session-reset-soon", severity: .info,
                             title: "Your session reset is approaching",
                             detail: "The window resets at \(resetText). Save your development progress so you can pick up cleanly with a fresh allowance.",
                             basis: "\(Formatting.percent(used)) used, \(Formatting.duration(minutesLeft * 60)) until reset."))
        }
        return out
    }

    // MARK: Weekly

    static func weeklyRules(_ w: WindowAnalysis, today: TodayEstimate?, now: Date) -> [Recommendation] {
        var out: [Recommendation] = []
        let used = w.usedPercent
        guard let reset = w.resetsAt, reset > now else { return out }
        let resetText = Formatting.resetTime(reset, now: now)

        if used >= 99.5 {
            out.append(.init(id: "weekly-exhausted", severity: .critical,
                             title: "Weekly limit reached",
                             detail: "Your weekly allowance is used up until \(resetText) (in \(Formatting.countdown(to: reset, now: now))).",
                             basis: "Server reports \(Formatting.percent(used)) of the week used."))
            return out
        }

        guard w.confidence != .insufficient, let ratio = w.paceRatio,
              let expected = w.expectedPercentAtEvenPace else {
            let since = w.windowStart.map { Formatting.duration(now.timeIntervalSince($0)) } ?? "recently"
            out.append(.init(id: "weekly-insufficient", severity: .info,
                             title: "Not enough data for pace advice yet",
                             detail: "Your weekly window started \(since) ago. Pace guidance begins once a larger share of the week has passed.",
                             basis: "\(Formatting.percent(used)) used so far this week."))
            return out
        }

        let paceBasis = "\(Formatting.percent(used)) used with \(Formatting.percent(expected)) of the week elapsed (\(String(format: "%.2f", ratio))× even pace)."
        var warned = false

        if let exhaust = w.projectedExhaustion {
            let early = reset.timeIntervalSince(exhaust)
            out.append(.init(id: "weekly-exhaust", severity: ratio >= 1.5 || early > 36 * 3600 ? .critical : .warning,
                             title: "Your current pace may exhaust your weekly allowance before the reset",
                             detail: "At this week's average speed (\(Formatting.ratePerDay(w.averageRatePerHour))) you'd reach 100% around \(Formatting.resetTime(exhaust, now: now)) — about \(Formatting.duration(early)) before the \(resetText) reset.",
                             basis: paceBasis))
            warned = true
        } else if ratio >= 1.2 && used >= 10 {
            out.append(.init(id: "weekly-fast", severity: .caution,
                             title: "You're consuming your weekly allowance faster than expected",
                             detail: "Projected \(Formatting.percent(w.projectedAtReset)) by the \(resetText) reset if this pace continues.",
                             basis: paceBasis))
            warned = true
        }

        // Unusually high recent speed compared with the week's average.
        if let recent = w.recentRatePerHour, let avg = w.averageRatePerHour, avg > 0.01,
           recent / avg >= 2, w.confidence == .measured {
            let hoursLeft = reset.timeIntervalSince(now) / 3600
            if used + recent * hoursLeft >= 100 {
                out.append(.init(id: "weekly-spike", severity: .caution,
                                 title: "Usage pace is unusually high",
                                 detail: "Your recent speed would use the remaining \(Formatting.percent(100 - used)) before the reset if sustained.",
                                 basis: "Recent: \(Formatting.ratePerDay(recent)) vs weekly average \(Formatting.ratePerDay(avg)) (\(w.recentRateBasis ?? "recent samples"))."))
                warned = true
            }
        }

        if !warned {
            if ratio < 0.6, let f = w.elapsedFraction, f >= 0.4 {
                let hoursLeft = max(1, reset.timeIntervalSince(now) / 3600)
                let perDay = (100 - used) / (hoursLeft / 24)
                out.append(.init(id: "weekly-headroom", severity: .positive,
                                 title: "You have headroom this week",
                                 detail: "You could use about \(Formatting.percent(min(perDay, 100 - used))) of the weekly allowance per day until the \(resetText) reset.",
                                 basis: paceBasis))
            } else {
                out.append(.init(id: "weekly-balanced", severity: .positive,
                                 title: "Your usage is balanced. Continue at your current pace.",
                                 detail: "Projected \(Formatting.percent(w.projectedAtReset)) by the \(resetText) reset.",
                                 basis: paceBasis))
            }
        }

        if let t = today, let frac = t.budgetFraction, let budget = t.evenPaceBudgetPercent,
           frac >= 1.25, t.consumedPercent >= 3, !warned {
            out.append(.init(id: "today-over", severity: .caution,
                             title: "Heavy day so far",
                             detail: "Today's activity is above an even daily share of what's left this week. Lighter days later keep you on track.",
                             basis: "Estimated \(Formatting.percent(t.consumedPercent, digits: 1)) today vs even-pace share \(Formatting.percent(budget, digits: 1)) (estimate)."))
        }
        return out
    }
}
