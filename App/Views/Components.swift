import AppKit
import SwiftUI

// MARK: - Glass surfaces

/// Rounded glass card. `.glass` is a near-white (or warm graphite) pane over the blurred
/// desktop; `.tinted` is the darker clay-and-sand pane used for estimates. With Reduce
/// Transparency on, both become solid.
struct Card<Content: View>: View {
    enum Style { case glass, tinted }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var style: Style = .glass
    var padding: CGFloat = 20
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Light text on the tinted pane, whatever the system appearance.
            .environment(\.colorScheme, style == .tinted ? .dark : scheme)
            .background {
                ZStack {
                    switch (style, reduceTransparency) {
                    case (.glass, false):
                        shape.fill(PulseTheme.glassFill(scheme))
                    case (.glass, true):
                        shape.fill(PulseTheme.cardBackground(scheme))
                    case (.tinted, false):
                        shape.fill(LinearGradient(colors: PulseTheme.tintedGlass,
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                        shape.fill(RadialGradient(colors: [PulseTheme.hex(0xFADCBE).opacity(0.45), .clear],
                                                  center: .topTrailing, startRadius: 0, endRadius: 190))
                    case (.tinted, true):
                        shape.fill(PulseTheme.hex(0x3A2C25))
                    }
                    shape.strokeBorder(style == .tinted
                                       ? LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.08)],
                                                        startPoint: .top, endPoint: .bottom)
                                       : PulseTheme.glassRim(scheme),
                                       lineWidth: 1)
                }
                .shadow(color: PulseTheme.glassShadow(scheme), radius: 18, y: 10)
            }
    }
}

/// Live blur of the desktop behind the window with a warm wash on top, so the window
/// takes on the colours of the wallpaper. Solid with Reduce Transparency.
struct GlassBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            PulseTheme.windowBackground(scheme)
        } else {
            ZStack {
                BehindWindowBlur()
                LinearGradient(colors: PulseTheme.windowTint(scheme), startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.material = .sidebar
        v.state = .followsWindowActiveState
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Small translucent fill for chips, pills and inline panels.
struct GlassChip: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 16

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            shape.fill(Color.white.opacity(scheme == .dark ? 0.07 : 0.55))
                .overlay(shape.strokeBorder(.white.opacity(scheme == .dark ? 0.10 : 0.85), lineWidth: 1))
        }
    }
}

extension View {
    func glassChip(radius: CGFloat = 16) -> some View { modifier(GlassChip(radius: radius)) }
}

// MARK: - Buttons

/// Liquid-glass circle with a symbol: a bright highlight, a white rim and a faint
/// coral/blue edge where the light splits.
struct GlassOrb: View {
    @Environment(\.colorScheme) private var scheme
    var systemImage: String
    var size: CGFloat = 36

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            Circle().fill(RadialGradient(
                colors: dark ? [.white.opacity(0.30), .white.opacity(0.07), .white.opacity(0.16)]
                             : [.white, .white.opacity(0.55), PulseTheme.hex(0xECE8F0).opacity(0.5), .white.opacity(0.9)],
                center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: size * 0.75))
            Circle().strokeBorder(PulseTheme.hex(0x7896FF).opacity(dark ? 0.30 : 0.38), lineWidth: 1.2)
                .offset(x: 0.8, y: 1)
            Circle().strokeBorder(PulseTheme.hex(0xFFAA8C).opacity(dark ? 0.28 : 0.42), lineWidth: 1.2)
                .offset(x: -0.8, y: -0.8)
            Circle().strokeBorder(.white.opacity(dark ? 0.22 : 0.95), lineWidth: 1)
            Image(systemName: systemImage)
                .font(.system(size: size * 0.36, weight: .medium))
                .foregroundStyle(.primary)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(dark ? 0.35 : 0.10), radius: 7, y: 4)
    }
}

/// Shrinks slightly while pressed; used with `GlassOrb` labels.
struct GlassPressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Circle())
    }
}

/// Capsule button: glass by default, filled clay when prominent.
struct GlassCapsuleStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(prominent ? .semibold : .medium))
            .padding(.horizontal, 14)
            .frame(minHeight: 30)
            .foregroundStyle(prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .background {
                if prominent {
                    Capsule().fill(LinearGradient(colors: PulseTheme.prominent, startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 1))
                        .shadow(color: PulseTheme.prominent[1].opacity(0.35), radius: 6, y: 3)
                } else {
                    Capsule().fill(Color.white.opacity(scheme == .dark ? 0.10 : 0.7))
                        .overlay(Capsule().strokeBorder(.white.opacity(scheme == .dark ? 0.18 : 0.95), lineWidth: 1))
                        .shadow(color: .black.opacity(scheme == .dark ? 0.3 : 0.08), radius: 4, y: 2)
                }
            }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Segmented control drawn as a glass pill with a sliding selection.
struct GlassSegmented<Option: Hashable & Identifiable>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns
    var options: [Option]
    @Binding var selection: Option
    var title: (Option) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = option == selection
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85)) { selection = option }
                } label: {
                    Text(title(option))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(selected ? .primary : .secondary)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background {
                            if selected {
                                Capsule().fill(Color.white.opacity(scheme == .dark ? 0.16 : 0.96))
                                    .shadow(color: .black.opacity(scheme == .dark ? 0.3 : 0.1), radius: 4, y: 2)
                                    .matchedGeometryEffect(id: "selection", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .glassChip(radius: 18)
    }
}

// MARK: - Numbers and sparklines

/// Large, light number with a small superscript change, as on the reference cards.
struct BigMetric: View {
    var label: String? = nil
    var dot: Color? = nil
    var tag: ProvenanceTag.Kind? = nil
    var value: String
    var change: Double? = nil
    var changeDigits = 0
    var size: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label {
                HStack(spacing: 6) {
                    if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
                    Text(label).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    if let tag { ProvenanceTag(kind: tag) }
                }
            }
            HStack(alignment: .top, spacing: 3) {
                Text(value)
                    .font(.system(size: size, weight: .regular))
                    .tracking(-size * 0.03)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let changeText {
                    Text(changeText)
                        .font(.system(size: max(11, size * 0.3)))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .padding(.top, size * 0.05)
                        .help("Change in the last hour")
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var changeText: String? {
        guard let change, change.isFinite, change > 0 else { return nil }
        let text = String(format: "+%.\(changeDigits)f", change)
        return Double(text.dropFirst()) == 0 ? nil : text
    }
}

/// Thin vertical ticks on a baseline; the latest few are drawn in full ink.
struct TickSparkline: View {
    var values: [Double]
    var highlightLast = 5

    var body: some View {
        let top = max(values.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(values.indices, id: \.self) { i in
                Capsule()
                    .fill(i >= values.count - highlightLast ? Color.primary : Color.primary.opacity(0.22))
                    .frame(width: 2, height: 4 + values[i] / top * 34)
            }
        }
        .frame(height: 40, alignment: .bottom)
        .padding(.bottom, 2)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.18)).frame(height: 1) }
        .accessibilityHidden(true)
    }
}

/// Smooth line with dots on its two highest peaks.
struct WaveSparkline: View {
    var values: [Double]
    var width: CGFloat = 100
    var height: CGFloat = 42

    var body: some View {
        let pts = points()
        ZStack(alignment: .topLeading) {
            SmoothLine(points: pts)
                .stroke(Color.secondary, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            ForEach(peaks(), id: \.self) { i in
                Circle().fill(Color.primary).frame(width: 7, height: 7).position(pts[i])
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    private func points() -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let top = max(values.max() ?? 0, 0.0001)
        return values.indices.map { i in
            CGPoint(x: 4 + CGFloat(i) * (width - 8) / CGFloat(values.count - 1),
                    y: height - 4 - CGFloat(values[i] / top) * (height - 8))
        }
    }

    /// Indices of the two highest local maxima (or the single highest value).
    private func peaks() -> [Int] {
        guard values.count > 1, (values.max() ?? 0) > 0 else { return [] }
        let local = values.indices.filter { i in
            (i == 0 || values[i] > values[i - 1]) && (i == values.count - 1 || values[i] > values[i + 1])
        }
        let best = local.sorted { values[$0] > values[$1] }.prefix(2)
        return best.isEmpty ? [values.indices.max { values[$0] < values[$1] }!] : Array(best)
    }
}

/// Catmull-Rom curve through the points.
private struct SmoothLine: Shape {
    var points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        p.move(to: first)
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            p.addCurve(to: p2,
                       control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                       control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        return p
    }
}

// MARK: - Rings, rows and status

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
            Circle().fill(color).frame(width: 8, height: 8)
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
        let color = PulseTheme.severityColor(rec.severity)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: rec.severity.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(Circle().fill(color.opacity(0.16)))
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
            .padding(.horizontal, 12).padding(.vertical, 7)
            .glassChip(radius: 14)
        }
    }
}
