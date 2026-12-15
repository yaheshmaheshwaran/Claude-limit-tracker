import AppKit
import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openWindow) private var openWindow
    @State private var chartMode: ChartMode = .daily

    enum ChartMode: String, CaseIterable, Identifiable {
        case daily = "Daily activity", weekly = "Weekly %", session = "Session % (24h)"
        var id: String { rawValue }
    }

    var body: some View {
        let s = model.state
        TimelineView(.periodic(from: .now, by: 10)) { ctx in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(s)
                    if s.status.isError { errorBanner(s) }
                    hero(s, now: ctx.date)
                    HStack(alignment: .top, spacing: 16) {
                        sessionCard(s, now: ctx.date)
                        weeklyCard(s, now: ctx.date)
                        todayCard(s)
                    }
                    chartCard(s)
                    recommendationsCard(s)
                    footer(s)
                }
                .padding(24)
                .padding(.top, 8)
            }
        }
        .background(PulseTheme.windowBackground(scheme).ignoresSafeArea())
    }

    // MARK: Sections

    private func header(_ s: PulseState) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pacer").font(.system(size: 26, weight: .bold, design: .rounded))
                Text(s.subscription.map { "Claude \($0.capitalized) · usage limits" } ?? "Claude usage limits")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            StatusPill(state: s)
            Button {
                Task { await model.refresh(userInitiated: true) }
            } label: {
                if model.isRefreshing { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
            }
            .buttonStyle(.bordered).clipShape(Capsule())
            .help("Refresh now")
            Button { openWindow(id: "settings"); NSApp.activate(ignoringOtherApps: true) } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.bordered).clipShape(Capsule())
            .help("Settings")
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
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.12)))
    }

    private func hero(_ s: PulseState, now: Date) -> some View {
        Card(padding: 22) {
            HStack(spacing: 32) {
                AnimatedPulseRings(state: s)
                    .frame(width: 210, height: 210)
                VStack(alignment: .leading, spacing: 16) {
                    heroMetric(color: PulseTheme.session, title: "5-hour session",
                               value: Formatting.percent(s.session?.usedPercent),
                               sub: s.session?.resetsAt.map { "resets in \(Formatting.countdown(to: $0, now: now))" } ?? "no active window",
                               tag: .server)
                    heroMetric(color: PulseTheme.weekly, title: "Weekly",
                               value: Formatting.percent(s.weekly?.usedPercent),
                               sub: s.weekly?.resetsAt.map { "resets in \(Formatting.countdown(to: $0, now: now))" } ?? "—",
                               tag: .server)
                    heroMetric(color: PulseTheme.daily, title: "Today (of weekly allowance)",
                               value: Formatting.percent(s.today?.consumedPercent, digits: 1),
                               sub: s.today?.evenPaceBudgetPercent.map { "even-pace share \(Formatting.percent($0, digits: 1))" } ?? "collecting history",
                               tag: .estimate)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func heroMetric(color: Color, title: String, value: String, sub: String, tag: ProvenanceTag.Kind) -> some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4, height: 42).shadow(color: color.opacity(0.7), radius: 4)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(color)
                    ProvenanceTag(kind: tag)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(sub).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func sessionCard(_ s: PulseState, now: Date) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label("Session", systemImage: "timer").font(.headline).foregroundStyle(PulseTheme.session)
                StatRow(label: "Used", value: Formatting.percent(s.session?.usedPercent), tag: .server)
                StatRow(label: "Remaining", value: Formatting.percent(s.session?.remainingPercent))
                StatRow(label: "Resets in", value: Formatting.countdown(to: s.session?.resetsAt, now: now))
                StatRow(label: "Reset at", value: Formatting.resetTime(s.session?.resetsAt, now: now), tag: .server)
                Divider()
                StatRow(label: "Speed", value: Formatting.ratePerHour(s.session?.recentRatePerHour ?? s.session?.averageRatePerHour))
                StatRow(label: "Projected at reset", value: Formatting.percent(s.session?.projectedAtReset.map { min($0, 999) }))
                if let ex = s.session?.projectedExhaustion {
                    StatRow(label: "Limit at current pace", value: Formatting.resetTime(ex, now: now))
                }
            }
        }
    }

    private func weeklyCard(_ s: PulseState, now: Date) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label("Weekly", systemImage: "calendar").font(.headline).foregroundStyle(PulseTheme.weekly)
                StatRow(label: "Used", value: Formatting.percent(s.weekly?.usedPercent), tag: .server)
                StatRow(label: "Remaining", value: Formatting.percent(s.weekly?.remainingPercent))
                StatRow(label: "Resets in", value: Formatting.countdown(to: s.weekly?.resetsAt, now: now))
                StatRow(label: "Reset at", value: Formatting.resetTime(s.weekly?.resetsAt, now: now), tag: .server)
                Divider()
                StatRow(label: "Pace", value: s.weekly?.paceRatio.map { String(format: "%.2f× even", $0) } ?? "—")
                StatRow(label: "Average speed", value: Formatting.ratePerDay(s.weekly?.averageRatePerHour))
                StatRow(label: "Projected at reset", value: Formatting.percent(s.weekly?.projectedAtReset.map { min($0, 999) }))
            }
        }
    }

    private func todayCard(_ s: PulseState) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Today", systemImage: "sun.max").font(.headline).foregroundStyle(PulseTheme.daily)
                    ProvenanceTag(kind: .estimate)
                }
                StatRow(label: "Activity", value: Formatting.percent(s.today?.consumedPercent, digits: 1))
                StatRow(label: "Even-pace share", value: Formatting.percent(s.today?.evenPaceBudgetPercent, digits: 1))
                StatRow(label: "Of share used", value: Formatting.percent(s.today?.budgetFraction.map { $0 * 100 }))
                StatRow(label: "Samples today", value: "\(s.today?.samples ?? 0)")
                Divider()
                Text("Sum of weekly-% increases Pacer observed today. Claude has no daily limit; the even-pace share is what's left this week divided by the days remaining.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if s.today?.hasGaps == true {
                    Text("Includes activity from a period when Pacer wasn't running, so it may belong partly to another day.")
                        .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func chartCard(_ s: PulseState) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("History").font(.headline)
                    Spacer()
                    Picker("", selection: $chartMode) {
                        ForEach(ChartMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 360)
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
                HStack(spacing: 16) {
                    if chartMode == .daily {
                        LegendDot(color: PulseTheme.daily, title: "Estimated % of weekly allowance used per day")
                    } else {
                        LegendDot(color: chartMode == .weekly ? PulseTheme.weekly : PulseTheme.session,
                                  title: "Server-reported utilisation at each refresh")
                    }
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
                Text("Recommendations").font(.headline)
                if s.recommendations.isEmpty {
                    Text("No recommendations yet.").foregroundStyle(.secondary)
                }
                ForEach(s.recommendations) { RecommendationRow(rec: $0) }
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
    }
}
