import SwiftUI

import AppKit

/// Claude palette: coral (session), sand (weekly), cream (today estimate).
/// Every colour adapts to light and dark appearance.
enum PulseTheme {
    static func dyn(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua, .vibrantDark, .vibrantLight]).map {
                $0 == .darkAqua || $0 == .vibrantDark } ?? false
            return NSColor(hex: isDark ? dark : light)
        })
    }

    static let sessionColors: [Color] = [dyn(0xC15F3C, 0xB0532F), dyn(0xE2855C, 0xD97757)]
    static let weeklyColors:  [Color] = [dyn(0xB8916A, 0x9E7A52), dyn(0xDDBF93, 0xC6A77C)]
    static let dailyColors:   [Color] = [dyn(0xE8DFCB, 0xC2AC85), dyn(0xFAF8F2, 0xDCC9A6)]

    static var session: Color { sessionColors[1] }
    static var weekly: Color { weeklyColors[1] }
    static var daily: Color { dailyColors[1] }
    /// Accent used for "estimate" labels.
    static let estimate = dyn(0xE2855C, 0xB0532F)

    static func severityColor(_ s: Recommendation.Severity) -> Color {
        switch s {
        case .info: return .secondary
        case .positive: return .green
        case .caution: return .yellow
        case .warning: return .orange
        case .critical: return .red
        }
    }

    /// Warm graphite cards that adapt to light and dark mode.
    static func cardBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(nsColor: NSColor(hex: 0x23201D)) : Color(nsColor: NSColor(hex: 0xFAF8F3))
    }

    static func windowBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(nsColor: NSColor(hex: 0x141312)) : Color(nsColor: NSColor(hex: 0xECE7DC))
    }

    // MARK: Glass (app windows)

    static func hex(_ v: UInt32) -> Color { Color(nsColor: NSColor(hex: v)) }

    /// Fill of a glass card: near-white over the blurred desktop by day, warm graphite at night.
    static func glassFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? hex(0x221E1B).opacity(0.62) : Color.white.opacity(0.78)
    }

    /// Light catching the card's edge: bright at the top, fading towards the bottom.
    static func glassRim(_ scheme: ColorScheme) -> LinearGradient {
        LinearGradient(colors: scheme == .dark ? [.white.opacity(0.14), .white.opacity(0.04)]
                                               : [.white.opacity(0.95), .white.opacity(0.45)],
                       startPoint: .top, endPoint: .bottom)
    }

    static func glassShadow(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .black.opacity(0.35) : hex(0x46301C).opacity(0.13)
    }

    /// The "dark glass" card (Today): clay into graphite into sand.
    static let tintedGlass: [Color] = [hex(0x96482C).opacity(0.82), hex(0x382A24).opacity(0.84), hex(0x765A3C).opacity(0.78)]

    /// Warm wash over the live desktop blur behind the app's windows.
    static func windowTint(_ scheme: ColorScheme) -> [Color] {
        scheme == .dark ? [hex(0x2A2420).opacity(0.45), hex(0x141110).opacity(0.62)]
                        : [hex(0xF6EFE6).opacity(0.42), hex(0xE6D9CA).opacity(0.55)]
    }

    /// Filled, prominent action (Open Dashboard).
    static let prominent: [Color] = [hex(0xD0714B), hex(0xA9502E)]

    /// Translucent tint laid over the system material for widget backgrounds.
    /// Tint over the widget background. Over the blurred wallpaper it is translucent (glass);
    /// without a backdrop it is a near-solid warm graphite.
    static func widgetTint(_ scheme: ColorScheme, overBackdrop: Bool) -> [Color] {
        let (a, b): (Double, Double) = overBackdrop ? (scheme == .dark ? (0.42, 0.55) : (0.40, 0.50)) : (0.92, 0.96)
        return scheme == .dark
            ? [Color(nsColor: NSColor(hex: 0x2A2622)).opacity(a), Color(nsColor: NSColor(hex: 0x151413)).opacity(b)]
            : [Color(nsColor: NSColor(hex: 0xFBF9F4)).opacity(a), Color(nsColor: NSColor(hex: 0xEDE8DD)).opacity(b)]
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// A single Activity-style ring. `progress` is a fraction (1.0 = full); nil draws an empty track.
struct ActivityRing: View {
    var progress: Double?
    var colors: [Color]
    var lineWidth: CGFloat
    var glow: Bool = true
    var glowPhase: Double = 0     // 0…1, drives a subtle breathing glow in the app

    var body: some View {
        let p = min(max(progress ?? 0, 0), 1)
        ZStack {
            Circle()
                .stroke(colors[0].opacity(0.18), lineWidth: lineWidth)
            if p > 0.0005 {
                Circle()
                    .trim(from: 0, to: p)
                    .stroke(
                        AngularGradient(gradient: Gradient(colors: colors),
                                        center: .center,
                                        startAngle: .degrees(0),
                                        endAngle: .degrees(360 * p)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: glow ? colors[1].opacity(0.45 + 0.25 * glowPhase) : .clear,
                            radius: glow ? lineWidth * (0.35 + 0.25 * glowPhase) : 0)
            }
        }
        .padding(lineWidth / 2)
    }
}

/// Three concentric rings: session (outer, blue), weekly (purple), daily estimate (inner, orange).
struct PulseRings: View {
    var session: Double?
    var weekly: Double?
    var daily: Double?
    var lineWidthRatio: CGFloat = 0.115
    var glow: Bool = true
    var glowPhase: Double = 0

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let lw = size * lineWidthRatio
            let gap = lw * 1.12
            ZStack {
                ActivityRing(progress: session, colors: PulseTheme.sessionColors, lineWidth: lw, glow: glow, glowPhase: glowPhase)
                ActivityRing(progress: weekly, colors: PulseTheme.weeklyColors, lineWidth: lw, glow: glow, glowPhase: glowPhase)
                    .padding(gap)
                ActivityRing(progress: daily, colors: PulseTheme.dailyColors, lineWidth: lw, glow: glow, glowPhase: glowPhase)
                    .padding(gap * 2)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

extension PulseState {
    var sessionFraction: Double? { session.map { $0.usedPercent / 100 } }
    var weeklyFraction: Double? { weekly.map { $0.usedPercent / 100 } }
    /// Today's estimated activity relative to the even-pace daily share.
    var dailyFraction: Double? { today?.budgetFraction }
}

/// Small "Server" / "Estimate" provenance tag.
struct ProvenanceTag: View {
    enum Kind { case server, estimate }
    var kind: Kind

    var body: some View {
        Text(kind == .server ? "SERVER" : "ESTIMATE")
            .font(.system(size: 8, weight: .bold, design: .rounded))
            .tracking(0.5)
            .padding(.horizontal, 4).padding(.vertical, 1.5)
            .foregroundStyle(kind == .server ? Color.green : PulseTheme.estimate)
            .background(Capsule().fill((kind == .server ? Color.green : PulseTheme.estimate).opacity(0.15)))
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel(kind == .server ? "Server-reported value" : "Locally estimated value")
    }
}
