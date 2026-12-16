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
                    Text("Pacer").font(.system(size: 16, weight: .semibold))
                    Spacer()
                    StatusPill(state: s)
                }

                HStack(spacing: 18) {
                    AnimatedPulseRings(state: s)
                        .frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 8) {
                        row(PulseTheme.session, "Session", Formatting.percent(s.session?.usedPercent),
                            "\(Formatting.countdown(to: s.session?.resetsAt, now: ctx.date)) · \(Formatting.resetTime(s.session?.resetsAt, now: ctx.date))")
                        row(PulseTheme.weekly, "Weekly", Formatting.percent(s.weekly?.usedPercent),
                            "\(Formatting.countdown(to: s.weekly?.resetsAt, now: ctx.date)) · \(Formatting.resetTime(s.weekly?.resetsAt, now: ctx.date))")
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
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassChip(radius: 18)
                }

                HStack {
                    Button {
                        Task { await model.refresh(userInitiated: true) }
                    } label: {
                        Label(model.isRefreshing ? "Refreshing…" : "Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(GlassCapsuleStyle())
                    .disabled(model.isRefreshing)
                    Spacer()
                    Button {
                        openWindow(id: "dashboard"); NSApp.activate(ignoringOtherApps: true)
                    } label: {
                        HStack(spacing: 8) {
                            Text("Open Dashboard")
                            Text("⌘D").fontWeight(.medium).opacity(0.8)
                        }
                    }
                    .keyboardShortcut("d")
                    .buttonStyle(GlassCapsuleStyle(prominent: true))
                }
                if CrashReporting.isConfigured && settings.crashReportingConsent == nil {
                    CrashReportingPrompt(consent: $settings.crashReportingConsent)
                }
                if let version = updater.availableVersion {
                    HStack {
                        Label("Pacer \(version) is available", systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(PulseTheme.estimate)
                        Spacer()
                        Button("Install…") { updater.checkForUpdates() }
                            .buttonStyle(GlassCapsuleStyle())
                    }
                    .font(.callout)
                    .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PulseTheme.session.opacity(0.12)))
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
            .padding(18)
            .frame(width: 360)
        }
    }

    private func row(_ color: Color, _ title: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text(value).font(.system(size: 20, weight: .regular)).tracking(-0.5).monospacedDigit()
            }
            Text(sub).font(.caption).foregroundStyle(.secondary).padding(.leading, 13)
        }
        .accessibilityElement(children: .combine)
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
                Button("No thanks") { consent = false }.buttonStyle(GlassCapsuleStyle())
                Button("Allow") { consent = true }.buttonStyle(GlassCapsuleStyle(prominent: true))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PulseTheme.session.opacity(0.10)))
    }
}
