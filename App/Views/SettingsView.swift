import SwiftUI
import UserNotifications

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            DataSourceSettings().tabItem { Label("Data", systemImage: "antenna.radiowaves.left.and.right") }
            NotificationSettings().tabItem { Label("Alerts", systemImage: "bell.badge") }
            AboutSettings().tabItem { Label("Privacy", systemImage: "lock.shield") }
        }
        .padding(20)
        .tint(PulseTheme.session)
        .background(GlassBackground().ignoresSafeArea())
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var updater: AppUpdater
    @State private var confirmClear = false

    var body: some View {
        Form {
            Picker("Menu bar shows", selection: $settings.menuBarDisplay) {
                ForEach(MenuBarDisplay.allCases) { Text($0.label).tag($0) }
            }
            Stepper(value: $settings.refreshMinutes, in: 2...30) {
                Text("Refresh every \(settings.refreshMinutes) minutes")
            }
            Text("Polling more often than every few minutes can trigger the server's rate limits; Pacer backs off automatically.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
            LabeledContent("History") {
                HStack {
                    Text("\(model.historyCount) observations")
                    Button("Clear…", role: .destructive) { confirmClear = true }
                }
            }
            Section("Updates") {
                LabeledContent("Version", value: updater.currentVersion)
                if updater.isAvailable {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { updater.automaticallyChecks },
                        set: { updater.setAutomaticallyChecks($0) }))
                    Button("Check for Updates…") { updater.checkForUpdates() }
                        .disabled(!updater.canCheckForUpdates)
                    Text("Checks GitHub once a day. Updates are verified with the developer's signature before they install.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Updates are not configured in this build.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .confirmationDialog("Clear all usage history?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { model.clearHistory() }
        } message: {
            Text("Speed, pace and daily estimates will start again from new observations. This can't be undone.")
        }
    }
}

private struct DataSourceSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Toggle("Use account usage endpoint", isOn: $settings.useAccountEndpoint)
                LabeledContent("Status", value: model.state.status.userMessage)
                LabeledContent("Last successful refresh", value: Formatting.fullDate(model.state.lastSuccessfulRefresh))
                Text("Reads the 5-hour and weekly utilisation and exact reset times that Claude Code's /usage shows. It covers your whole account (claude.ai, Desktop and Code). Pacer uses Claude Code's existing sign-in read-only from the Keychain — choose “Always Allow” when macOS asks. This endpoint is undocumented and may change.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Account (primary)") }

            Section {
                LabeledContent("Status", value: bridgeText)
                HStack {
                    if model.bridgeStatus == .installed {
                        Button("Remove from Claude Code") { model.uninstallBridge() }
                    } else {
                        Button(model.bridgeStatus == .installedElsewhere ? "Repair" : "Install in Claude Code") { model.installBridge() }
                            .disabled(model.bridgeStatus == .claudeCodeNotFound)
                    }
                    Button("Check") { model.refreshBridgeStatus() }
                }
                if let m = model.bridgeMessage { Text(m).font(.caption).foregroundStyle(.secondary) }
                Text("Uses Claude Code's documented status-line data (rate_limits). Updates whenever Claude Code receives a response, with no extra network requests. Your existing status line is kept and still runs. Edits ~/.claude/settings.json and saves a backup first.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Claude Code status line (optional)") }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onAppear { model.refreshBridgeStatus() }
    }

    private var bridgeText: String {
        switch model.bridgeStatus {
        case .installed: return "Installed"
        case .installedElsewhere: return "Installed for another copy of Pacer"
        case .notInstalled: return "Not installed"
        case .claudeCodeNotFound: return "Claude Code not found (~/.claude missing)"
        }
    }
}

private struct NotificationSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @State private var auth: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Form {
            Section {
                Toggle("Enable notifications", isOn: $settings.notificationsEnabled)
                    .onChange(of: settings.notificationsEnabled) { _, on in
                        if on { Task { await NotificationManager.shared.requestAuthorization(); await reload() } }
                    }
                LabeledContent("macOS permission", value: authText)
                HStack {
                    Button("Request permission") { Task { await NotificationManager.shared.requestAuthorization(); await reload() } }
                    Button("Send test") { NotificationManager.shared.sendTest() }
                }
            }
            Section("Session usage reaches") {
                HStack { ForEach(AppSettings.thresholdOptions, id: \.self) { Toggle("\($0)%", isOn: settings.binding(for: $0, weekly: false)) } }
            }
            Section("Weekly usage reaches") {
                HStack { ForEach(AppSettings.thresholdOptions, id: \.self) { Toggle("\($0)%", isOn: settings.binding(for: $0, weekly: true)) } }
            }
            Section("Other alerts") {
                Toggle("Usage pace becomes unusually high", isOn: $settings.notifyPace)
                Toggle("Session reset approaching (when ≥ 50% used)", isOn: $settings.notifySessionReset)
                Stepper(value: $settings.sessionResetLeadMinutes, in: 5...60, step: 5) {
                    Text("Notify \(settings.sessionResetLeadMinutes) min before session reset")
                }
                .disabled(!settings.notifySessionReset)
                Toggle("Weekly reset within the hour", isOn: $settings.notifyWeeklyReset)
            }
            Text("Each alert fires at most once per limit window; pace alerts at most every 12 hours.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .task { await reload() }
    }

    private func reload() async { auth = await NotificationManager.shared.authorizationStatus() }

    private var authText: String {
        switch auth {
        case .authorized, .provisional: return "Allowed"
        case .denied: return "Denied — enable in System Settings › Notifications"
        default: return "Not requested"
        }
    }
}

private struct AboutSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            if CrashReporting.isConfigured {
                Section("Crash reports") {
                    Toggle("Send anonymous crash reports", isOn: Binding(
                        get: { settings.crashReportingConsent == true },
                        set: { settings.crashReportingConsent = $0 }))
                    Text("Sent to Sentry: the crash stack trace, app version, macOS version and Mac model, plus a random install ID for counting active users per version. Your computer name, home folder, sign-in and usage numbers are removed or never included.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Privacy & security") {
                Text("• Pacer never stores, logs or transmits your credentials. Claude Code's access token is read from the Keychain on demand, kept in memory only, and sent only to api.anthropic.com.")
                Text("• Pacer never refreshes or modifies Claude Code's sign-in.")
                Text("• Cached usage percentages and history are stored on this Mac only.")
                Text("• Update checks (only if you allow them) download a small feed file from GitHub. No usage data or credentials are sent.")
            }
            Section("Accuracy") {
                Text("• Session and weekly percentages and reset times are server-reported (marked SERVER).")
                Text("• Speed, pace, projections and today's activity are calculated from Pacer's own observations (marked ESTIMATE). Claude has no official daily limit.")
                Text("• Pacer only sees usage while it is running; history starts when you first launch it.")
            }
            Section("Widget data") {
                LabeledContent("Shared container", value: SharedStore.isUsingSharedContainer ? "Available" : "Unavailable (widgets cannot read data)")
                LabeledContent("App Group", value: SharedStore.appGroupID ?? "—")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .font(.callout)
    }
}
