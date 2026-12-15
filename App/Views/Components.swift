import SwiftUI

/// Rounded graphite card.
struct Card<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(PulseTheme.cardBackground(scheme))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.07 : 0.05)))
            )
    }
}

/// Rings with a gentle breathing glow (respects Reduce Motion).
struct AnimatedPulseRings: View {
    var state: PulseState
    @State private var phase: Double = 0
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PulseRings(session: appeared ? state.sessionFraction : 0,
                   weekly: appeared ? state.weeklyFraction : 0,
                   daily: appeared ? state.dailyFraction : 0,
                   glow: true, glowPhase: phase)
            .animation(.spring(response: 1.1, dampingFraction: 0.85), value: appeared)
            .animation(.spring(response: 0.8, dampingFraction: 0.9), value: state.sessionFraction)
            .animation(.spring(response: 0.8, dampingFraction: 0.9), value: state.weeklyFraction)
            .onAppear {
                appeared = true
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { phase = 1 }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Session \(Formatting.percent(state.session?.usedPercent)) used, weekly \(Formatting.percent(state.weekly?.usedPercent)) used, today \(Formatting.percent(state.today?.consumedPercent, digits: 1)) of weekly allowance, estimated")
    }
}

struct LegendDot: View {
    var color: Color
    var title: String
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8).shadow(color: color.opacity(0.6), radius: 3)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct StatRow: View {
    var label: String
    var value: String
    var tag: ProvenanceTag.Kind? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary)
            if let tag { ProvenanceTag(kind: tag) }
            Spacer()
            Text(value).monospacedDigit().fontWeight(.medium)
        }
        .font(.callout)
    }
}

struct RecommendationRow: View {
    var rec: Recommendation
    var showBasis = true

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: rec.severity.symbol)
                .font(.title3)
                .foregroundStyle(PulseTheme.severityColor(rec.severity))
            VStack(alignment: .leading, spacing: 3) {
                Text(rec.title).font(.callout.weight(.semibold))
                Text(rec.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if showBasis {
                    Text("Based on: \(rec.basis)").font(.caption).foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Live status pill: data freshness and last error.
struct StatusPill: View {
    var state: PulseState

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let age = state.dataAge(now: ctx.date)
            let stale = (age ?? .infinity) > 30 * 60
            let color: Color = state.latest == nil ? .gray : (state.status.isError || stale ? .orange : .green)
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7).shadow(color: color, radius: 3)
                Text(state.latest == nil ? "No data yet" : "Updated \(Formatting.ago(state.latest?.observedAt, now: ctx.date))")
                if let src = state.latest?.source {
                    Text("· \(src.shortLabel)").foregroundStyle(.secondary)
                }
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
        }
    }
}
