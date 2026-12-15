import AppKit
import WidgetKit
import SwiftUI

struct PulseEntry: TimelineEntry {
    let date: Date
    let state: PulseState
    let sharedContainerAvailable: Bool
    var backdrop: NSImage? = nil
}

struct PulseProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulseEntry {
        PulseEntry(date: Date(), state: .empty, sharedContainerAvailable: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (PulseEntry) -> Void) {
        completion(PulseEntry(date: Date(), state: SharedStore.loadState(),
                              sharedContainerAvailable: SharedStore.isUsingSharedContainer,
                              backdrop: NSImage(contentsOf: SharedStore.backdropURL)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseEntry>) -> Void) {
        let state = SharedStore.loadState()
        let shared = SharedStore.isUsingSharedContainer
        let now = Date()
        let backdrop = NSImage(contentsOf: SharedStore.backdropURL)
        // Re-render every 5 minutes so countdowns stay current; the app also
        // reloads timelines after each refresh.
        let entries = (0..<12).map { i in
            PulseEntry(date: now.addingTimeInterval(Double(i) * 300), state: state, sharedContainerAvailable: shared,
                       backdrop: backdrop)
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }
}

// MARK: - Views

struct PulseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    var entry: PulseEntry

    var body: some View {
        Group {
            if entry.state.latest == nil {
                EmptyWidgetView(entry: entry)
            } else {
                switch family {
                case .systemSmall: SmallPulseView(entry: entry)
                case .systemMedium: MediumPulseView(entry: entry)
                default: LargePulseView(entry: entry)
                }
            }
        }
        .containerBackground(for: .widget) {
            // Frosted glass: blurred wallpaper (written by the app) under a light warm tint and a
            // soft top highlight. In the Clear/Tinted styles macOS swaps this for real Liquid Glass.
            ZStack {
                if let backdrop = entry.backdrop {
                    Image(nsImage: backdrop).resizable().aspectRatio(contentMode: .fill)
                }
                LinearGradient(colors: PulseTheme.widgetTint(scheme, overBackdrop: entry.backdrop != nil),
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [Color.white.opacity(scheme == .dark ? 0.16 : 0.40), .clear],
                               startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45))
            }
        }
        .widgetURL(URL(string: "claudepulse://dashboard"))
    }
}

private struct EmptyWidgetView: View {
    var entry: PulseEntry
    var body: some View {
        VStack(spacing: 8) {
            PulseRings(session: nil, weekly: nil, daily: nil, glow: false)
                .frame(maxHeight: 60)
            Text("Pacer").font(.headline)
            Text(entry.sharedContainerAvailable ? "Open the app to load usage" : "App Group unavailable — see Settings › About")
                .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
}

private struct StaleLabel: View {
    var entry: PulseEntry
    var body: some View {
        let age = entry.state.dataAge(now: entry.date) ?? 0
        HStack(spacing: 3) {
            Circle().fill(age > 30 * 60 || entry.state.status.isError ? Color.orange : Color.green)
                .frame(width: 5, height: 5)
            Text("Updated \(Formatting.ago(entry.state.latest?.observedAt, now: entry.date))")
                .invalidatableContent()
            Spacer(minLength: 4)
            RefreshButton()
        }
        .font(.system(size: 9, weight: .medium))
        .foregroundStyle(.secondary)
    }
}

/// Asks the Claude Pulse app to refresh now.
private struct RefreshButton: View {
    var body: some View {
        Button(intent: RefreshUsageIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PulseTheme.session)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.primary.opacity(0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Refresh usage")
    }
}

private struct SmallPulseView: View {
    var entry: PulseEntry
    var body: some View {
        let s = entry.state
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                GlassSafeRings(state: s)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 0) {
                    Text("SESSION").font(.system(size: 9, weight: .semibold)).foregroundStyle(PulseTheme.session)
                    Text(Formatting.percent(s.session?.usedPercent))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 1) {
                Text("Resets in").font(.system(size: 10)).foregroundStyle(.secondary)
                Text(Formatting.countdown(to: s.session?.resetsAt, now: entry.date))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(PulseTheme.session)
            }
            StaleLabel(entry: entry)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MetricLine: View {
    var color: Color
    var title: String
    var value: String
    var sub: String
    var estimate: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            if estimate { ProvenanceTag(kind: .estimate) }
            Spacer(minLength: 4)
            Text(value).font(.system(size: 13, weight: .semibold, design: .rounded))
            Text(sub).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

private struct MediumPulseView: View {
    var entry: PulseEntry
    var body: some View {
        let s = entry.state
        HStack(spacing: 14) {
            GlassSafeRings(state: s)
                .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 6) {
                MetricLine(color: PulseTheme.session, title: "Session",
                           value: Formatting.percent(s.session?.usedPercent),
                           sub: "↻ " + Formatting.countdown(to: s.session?.resetsAt, now: entry.date))
                MetricLine(color: PulseTheme.weekly, title: "Weekly",
                           value: Formatting.percent(s.weekly?.usedPercent),
                           sub: "↻ " + Formatting.countdown(to: s.weekly?.resetsAt, now: entry.date))
                MetricLine(color: PulseTheme.daily, title: "Today",
                           value: Formatting.percent(s.today?.consumedPercent, digits: 1),
                           sub: "/ wk", estimate: true)
                if let r = s.topRecommendation {
                    HStack(alignment: .top, spacing: 4) {
                        Image(systemName: r.severity.symbol).foregroundStyle(PulseTheme.severityColor(r.severity))
                        Text(r.title).lineLimit(2)
                    }
                    .font(.system(size: 10, weight: .medium))
                    .padding(.top, 1)
                }
                StaleLabel(entry: entry)
            }
        }
    }
}

private struct LargePulseView: View {
    var entry: PulseEntry
    var body: some View {
        let s = entry.state
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                GlassSafeRings(state: s)
                    .frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 5) {
                    MetricLine(color: PulseTheme.session, title: "Session",
                               value: Formatting.percent(s.session?.usedPercent),
                               sub: Formatting.ratePerHour(s.session?.recentRatePerHour ?? s.session?.averageRatePerHour))
                    MetricLine(color: PulseTheme.weekly, title: "Weekly",
                               value: Formatting.percent(s.weekly?.usedPercent),
                               sub: Formatting.ratePerDay(s.weekly?.averageRatePerHour))
                    MetricLine(color: PulseTheme.daily, title: "Today",
                               value: Formatting.percent(s.today?.consumedPercent, digits: 1),
                               sub: "share " + Formatting.percent(s.today?.evenPaceBudgetPercent, digits: 1), estimate: true)
                    if let ratio = s.weekly?.paceRatio {
                        Text("Weekly pace \(String(format: "%.2f", ratio))× even · projected \(Formatting.percent(s.weekly?.projectedAtReset))")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 8) {
                ResetChip(color: PulseTheme.session, title: "Session reset",
                          date: s.session?.resetsAt, now: entry.date)
                ResetChip(color: PulseTheme.weekly, title: "Weekly reset",
                          date: s.weekly?.resetsAt, now: entry.date)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Daily activity · 7 days").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    ProvenanceTag(kind: .estimate)
                }
                DailyBarsChart(days: s.daily, budget: s.today?.evenPaceBudgetPercent, compact: true)
                    .frame(maxHeight: .infinity)
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(s.recommendations.prefix(2)) { r in
                    HStack(alignment: .top, spacing: 5) {
                        Image(systemName: r.severity.symbol).foregroundStyle(PulseTheme.severityColor(r.severity))
                        Text(r.title).lineLimit(2)
                    }
                    .font(.system(size: 10.5, weight: .medium))
                }
            }
            StaleLabel(entry: entry)
        }
    }
}

private struct ResetChip: View {
    var color: Color
    var title: String
    var date: Date?
    var now: Date
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Formatting.countdown(to: date, now: now))
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(color)
                Text(Formatting.resetTime(date, now: now)).font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

// MARK: - Rings that stay in colour on Liquid Glass

/// In the Clear/Tinted (accented) widget style macOS tints shapes white. The rings are
/// rendered to an image there and marked full-colour so the Claude palette survives.
struct GlassSafeRings: View {
    var state: PulseState
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .accented, let img = renderImage() {
            if #available(macOS 15.0, *) {
                Image(nsImage: img).resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .aspectRatio(1, contentMode: .fit)
            } else {
                Image(nsImage: img).resizable().aspectRatio(1, contentMode: .fit)
            }
        } else {
            PulseRings(session: state.sessionFraction, weekly: state.weeklyFraction, daily: state.dailyFraction)
        }
    }

    @MainActor private func renderImage() -> NSImage? {
        let view = PulseRings(session: state.sessionFraction, weekly: state.weeklyFraction,
                              daily: state.dailyFraction, glow: true)
            .frame(width: 160, height: 160)
            .padding(8)
        let r = ImageRenderer(content: view)
        r.scale = 2
        return r.nsImage
    }
}

// MARK: - Widget

struct PulseWidget: Widget {
    let kind = "ClaudePulseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PulseProvider()) { entry in
            PulseWidgetView(entry: entry)
        }
        .configurationDisplayName("Pacer")
        .description("Claude session and weekly limits with reset countdowns.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct PulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        PulseWidget()
    }
}
