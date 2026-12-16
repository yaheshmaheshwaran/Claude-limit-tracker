import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var updater: AppUpdater
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = model.state
        TimelineView(.periodic(from: .now, by: 10)) { ctx in
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Pacer").font(.system(size: 15, weight: .bold, design: .rounded))
                    Spacer()
                    StatusPill(state: s)
                }

                HStack(spacing: 18) {
                    AnimatedPulseRings(state: s)
                        .frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 9) {
                        row(PulseTheme.session, "Session", Formatting.percent(s.session?.usedPercent),
                            "↻ \(Formatting.countdown(to: s.session?.resetsAt, now: ctx.date)) · \(Formatting.resetTime(s.session?.resetsAt, now: ctx.date))")
                        row(PulseTheme.weekly, "Weekly", Formatting.percent(s.weekly?.usedPercent),
                            "↻ \(Formatting.countdown(to: s.weekly?.resetsAt, now: ctx.date)) · \(Formatting.resetTime(s.weekly?.resetsAt, now: ctx.date))")
                        row(PulseTheme.daily, "Today", Formatting.percent(s.today?.consumedPercent, digits: 1),
                            "estimate · share \(Formatting.percent(s.today?.evenPaceBudgetPercent, digits: 1))")
                    }
                }

                if s.status.isError {
                    Label(s.status.userMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let rec = s.topRecommendation {
                    RecommendationRow(rec: rec, showBasis: false)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
                }

                HStack {
                    Button {
                        Task { await model.refresh(userInitiated: true) }
                    } label: {
                        Label(model.isRefreshing ? "Refreshing…" : "Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isRefreshing)
                    Spacer()
                    Button {
                        openWindow(id: "dashboard"); NSApp.activate(ignoringOtherApps: true)
                    } label: { Label("Open Dashboard", systemImage: "rectangle.grid.2x2") }
                    .keyboardShortcut("d")
                    .buttonStyle(.borderedProminent)
                }
                if CrashReporting.isConfigured && settings.crashReportingConsent == nil {
                    CrashReportingPrompt(consent: $settings.crashReportingConsent)
                }
                if let version = updater.availableVersion {
                    HStack {
                        Label("Pacer \(version) is available", systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(.tint)
                        Spacer()
                        Button("Install…") { updater.checkForUpdates() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                    .font(.callout)
                }
                HStack {
                    Button("Settings…") { openWindow(id: "settings"); NSApp.activate(ignoringOtherApps: true) }
                        .buttonStyle(.link)
                    Spacer()
                    Text("Last success \(Formatting.ago(s.lastSuccessfulRefresh, now: ctx.date))")
                        .font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.link)
                }
                .font(.caption)
            }
            .padding(16)
            .frame(width: 360)
        }
    }

    private func row(_ color: Color, _ title: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7).shadow(color: color, radius: 2)
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(value).font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
            }
            Text(sub).font(.caption2).foregroundStyle(.secondary).padding(.leading, 13)
        }
    }
}


/// One-time, dismissible opt-in for anonymous crash reports.
private struct CrashReportingPrompt: View {
    @Binding var consent: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Help make Pacer more reliable?", systemImage: "stethoscope")
                .font(.callout.weight(.semibold))
            Text("Send anonymous crash reports and app-version usage counts. Never your sign-in, usage numbers or name. You can change this in Settings › Privacy.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("No thanks") { consent = false }
                Button("Allow") { consent = true }.buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.accentColor.opacity(0.08)))
    }
}
