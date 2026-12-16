import AppKit
import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var chartMode: ChartMode = .daily

    enum ChartMode: String, CaseIterable, Identifiable {
        case daily = "Daily activity", weekly = "Weekly %", session = "Session % (24h)"
        var id: String { rawValue }
    }

    var body: some View {
        let s = model.state
        TimelineView(.periodic(from: .now, by: 10)) { ctx in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header(s)
                        if s.status.isError { errorBanner(s) }
                        hero(s, now: ctx.date) { show($0, proxy) }
                        HStack(alignment: .top, spacing: 16) {
                            sessionCard(s, now: ctx.date) { show(.session, proxy) }
                            weeklyCard(s, now: ctx.date) { show(.weekly, proxy) }
                            todayCard(s, now: ctx.date) { show(.daily, proxy) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        chartCard(s).id("history")
                        recommendationsCard(s)
                        footer(s)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 36)
                    .padding(.bottom, 26)
                }
            }
        }
        .background(GlassBackground().ignoresSafeArea())
    }

    /// Switches the history chart and scrolls to it (the cards' ↗ buttons).
    private func show(_ mode: ChartMode, _ proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) {
            chartMode = mode
            proxy.scrollTo("history", anchor: .top)
        }
    }

    private func orb(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { GlassOrb(systemImage: symbol) }
            .buttonStyle(GlassPressStyle())
            .help(help)
            .accessibilityLabel(help)
    }

    // MARK: Sections

    private func header(_ s: PulseState) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pacer").font(.system(size: 28, weight: .semibold)).tracking(-0.5)
                Text(s.subscription.map { "Claude \($0.capitalized) · usage limits" } ?? "Claude usage limits")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            StatusPill(state: s)
            Button {
                Task { await model.refresh(userInitiated: true) }
            } label: {
                if model.isRefreshing {
                    ProgressView().controlSize(.small).frame(width: 36, height: 36)
                } else {
                    GlassOrb(systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(GlassPressStyle())
            .disabled(model.isRefreshing)
            .help("Refresh now")
            .accessibilityLabel("Refresh now")
            orb("gearshape", "Settings") { openWindow(id: "settings"); NSApp.activate(ignoringOtherApps: true) }
        }
    }

    private func errorBanner(_ s: PulseState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.status.userMessage).font(.callout)
                if s.latest != nil {
                    Text("Showing the last server-reported values from \(Formatting.fullDate(s.latest?.observedAt)).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.orange.opacity(0.16)))
    }

    private func hero(_ s: PulseState, now: Date, show: @escaping (ChartMode) -> Void) -> some View {
        Card(padding: 26) {
            HStack(spacing: 34) {
                AnimatedPulseRings(state: s)
                    .frame(width: 196, height: 196)
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text("Right now").font(.title3.weight(.medium))
                        Spacer()
                        orb("arrow.up.right", "Show session history") { show(.session) }
                    }
                    HStack(alignment: .top, spacing: 16) {
                        heroMetric(BigMetric(label: "5-hour session", dot: PulseTheme.session,
                                             value: Formatting.percent(s.session?.usedPercent),
                                             change: s.sessionChangeLastHour(now: now), size: 48),
                                   sub: s.session?.resetsAt.map { "Resets in \(Formatting.countdown(to: $0, now: now))\nat \(Formatting.resetTime($0, now: now))" } ?? "No active window")
                        heroMetric(BigMetric(label: "Weekly", dot: PulseTheme.weekly,
                                             value: Formatting.percent(s.weekly?.usedPercent),
                                             change: s.today?.consumedPercent, size: 48),
                                   sub: s.weekly?.resetsAt.map { "Resets in \(Formatting.countdown(to: $0, now: now))\n\(Formatting.resetTime($0, now: now))" } ?? "—")
                        heroMetric(BigMetric(label: "Today", dot: PulseTheme.dailyColors[0], tag: .estimate,
                                             value: Formatting.percent(s.today?.consumedPercent, digits: 1),
                                             change: s.weeklyChangeLastHour(now: now), changeDigits: 1, size: 48),
                                   sub: "of weekly allowance\n" + (s.today?.evenPaceBudgetPercent.map { "even-pace share \(Formatting.percent($0, digits: 1))" } ?? "collecting history"))
                    }
                }
            }
        }
    }

    private func heroMetric(_ metric: BigMetric, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            metric
            Text(sub).font(.callout).foregroundStyle(.secondary).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Title, ↗ button, big number with its sparkline, then the detailed rows.
    private func statCard<Spark: View, Rows: View>(_ title: String, tag: ProvenanceTag.Kind? = nil,
                                                  style: Card<AnyView>.Style = .glass, help: String,
                                                  open: @escaping () -> Void, metric: BigMetric,
                                                  @ViewBuilder spark: () -> Spark,
                                                  @ViewBuilder rows: () -> Rows) -> some View {
        let content = VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(title).font(.headline.weight(.medium))
                if let tag { ProvenanceTag(kind: tag) }
                Spacer()
                orb("arrow.up.right", help, action: open)
            }
            HStack(alignment: .bottom, spacing: 8) {
                metric
                Spacer(minLength: 0)
                spark()
            }
            Divider().opacity(0.6)
            VStack(alignment: .leading, spacing: 8) { rows() }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        return Card(style: style) { AnyView(content) }
    }

    private func sessionCard(_ s: PulseState, now: Date, open: @escaping () -> Void) -> some View {
        let spark = s.sessionSparkline(now: now)
        return statCard("Session", help: "Show session history", open: open,
                        metric: BigMetric(value: Formatting.percent(s.session?.usedPercent),
                                          change: s.sessionChangeLastHour(now: now), size: 40)) {
            if spark.contains(where: { $0 > 0 }) { TickSparkline(values: spark) }
        } rows: {
            StatRow(label: "Remaining", value: Formatting.percent(s.session?.remainingPercent))
            StatRow(label: "Resets in", value: Formatting.countdown(to: s.session?.resetsAt, now: now))
            StatRow(label: "Reset at", value: Formatting.resetTime(s.session?.resetsAt, now: now), tag: .server)
            StatRow(label: "Speed", value: Formatting.ratePerHour(s.session?.recentRatePerHour ?? s.session?.averageRatePerHour))
            StatRow(label: "Projected at reset", value: Formatting.percent(s.session?.projectedAtReset.map { min($0, 999) }))
            if let ex = s.session?.projectedExhaustion {
                StatRow(label: "Limit at current pace", value: Formatting.resetTime(ex, now: now))
            }
        }
    }

    private func weeklyCard(_ s: PulseState, now: Date, open: @escaping () -> Void) -> some View {
        let spark = s.dailySparkline
        return statCard("Weekly", help: "Show weekly history", open: open,
                        metric: BigMetric(value: Formatting.percent(s.weekly?.usedPercent),
                                          change: s.today?.consumedPercent, size: 40)) {
            if spark.contains(where: { $0 > 0 }) { WaveSparkline(values: spark) }
        } rows: {
            StatRow(label: "Remaining", value: Formatting.percent(s.weekly?.remainingPercent))
            StatRow(label: "Resets in", value: Formatting.countdown(to: s.weekly?.resetsAt, now: now))
            StatRow(label: "Reset at", value: Formatting.resetTime(s.weekly?.resetsAt, now: now), tag: .server)
            StatRow(label: "Pace", value: s.weekly?.paceRatio.map { String(format: "%.2f× even", $0) } ?? "—")
            StatRow(label: "Average speed", value: Formatting.ratePerDay(s.weekly?.averageRatePerHour))
            StatRow(label: "Projected at reset", value: Formatting.percent(s.weekly?.projectedAtReset.map { min($0, 999) }))
        }
    }

    private func todayCard(_ s: PulseState, now: Date, open: @escaping () -> Void) -> some View {
        let spark = s.todaySparkline(now: now)
        return statCard("Today", tag: .estimate, style: .tinted, help: "Show daily activity", open: open,
                        metric: BigMetric(value: Formatting.percent(s.today?.consumedPercent, digits: 1),
                                          change: s.weeklyChangeLastHour(now: now), changeDigits: 1, size: 40)) {
            if spark.contains(where: { $0 > 0 }) { WaveSparkline(values: spark, width: 84, height: 38) }
        } rows: {
            StatRow(label: "Even-pace share", value: Formatting.percent(s.today?.evenPaceBudgetPercent, digits: 1))
            StatRow(label: "Of share used", value: Formatting.percent(s.today?.budgetFraction.map { $0 * 100 }))
            StatRow(label: "Samples today", value: "\(s.today?.samples ?? 0)")
            Text("Sum of weekly-% increases Pacer observed today. Claude has no daily limit; the even-pace share is what's left this week divided by the days remaining.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            if s.today?.hasGaps == true {
                Text("Includes activity from a period when Pacer wasn't running, so it may belong partly to another day.")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func chartCard(_ s: PulseState) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("History").font(.headline.weight(.medium))
                    Spacer()
                    GlassSegmented(options: ChartMode.allCases, selection: $chartMode) { $0.rawValue }
                }
                Group {
                    switch chartMode {
                    case .daily:
                        if s.daily.allSatisfy({ $0.samples == 0 }) {
                            emptyChart("Daily activity appears after Pacer has observed your weekly usage change.")
                        } else {
                            DailyBarsChart(days: s.daily, budget: s.today?.evenPaceBudgetPercent)
                        }
                    case .weekly:
                        if s.weeklySeries.count < 2 { emptyChart("Collecting weekly history…") }
                        else { UtilizationLineChart(points: s.weeklySeries, colors: PulseTheme.weeklyColors) }
                    case .session:
                        if s.sessionSeries.count < 2 { emptyChart("Collecting session history…") }
                        else { UtilizationLineChart(points: s.sessionSeries, colors: PulseTheme.sessionColors) }
                    }
                }
                .frame(height: 190)
                if chartMode == .daily {
                    LegendDot(color: PulseTheme.daily, title: "Estimated % of weekly allowance used per day")
                } else {
                    LegendDot(color: chartMode == .weekly ? PulseTheme.weekly : PulseTheme.session,
                              title: "Server-reported utilisation at each refresh")
                }
            }
        }
    }

    private func emptyChart(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func recommendationsCard(_ s: PulseState) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("Recommendations").font(.headline.weight(.medium))
                if s.recommendations.isEmpty {
                    Text("No recommendations yet.").foregroundStyle(.secondary)
                }
                ForEach(Array(s.recommendations.enumerated()), id: \.element.id) { i, rec in
                    if i > 0 { Divider().opacity(0.6) }
                    RecommendationRow(rec: rec)
                }
            }
        }
    }

    private func footer(_ s: PulseState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                LegendDot(color: PulseTheme.session, title: "Session")
                LegendDot(color: PulseTheme.weekly, title: "Weekly")
                LegendDot(color: PulseTheme.daily, title: "Today (estimate)")
                Spacer()
                Text("Last successful refresh: \(Formatting.fullDate(s.lastSuccessfulRefresh))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ProvenanceTag(kind: .server)
                Text("reported by Anthropic's servers").font(.caption).foregroundStyle(.secondary)
                ProvenanceTag(kind: .estimate).padding(.leading, 8)
                Text("calculated locally by Pacer from observed history").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 6)
    }
}
