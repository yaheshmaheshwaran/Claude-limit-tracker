import AppKit
import Foundation
import SwiftUI
import WidgetKit
import ServiceManagement

/// Coordinates data sources, history, analysis, widgets and notifications.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var state: PulseState
    @Published private(set) var isRefreshing = false
    @Published private(set) var bridgeStatus: StatusLineBridge.Status = .notInstalled
    @Published var bridgeMessage: String?
    @Published private(set) var menuBarImage: NSImage?

    let settings: AppSettings
    private let client = AccountUsageClient()
    private var history: [UsageSnapshot]
    /// Access token cached in memory only, until it expires or is rejected.
    private var cachedToken: ClaudeCodeCredentials.Token?
    private var nextEndpointAttempt = Date.distantPast
    private var backoff: TimeInterval = 0
    private var lastFeedTimestamp: Date?
    private var loopTask: Task<Void, Never>?
    private var lastRefreshRequest = Date.distantPast
    private var spaceObserver: NSObjectProtocol?

    init(settings: AppSettings) {
        self.settings = settings
        self.state = SharedStore.loadState()
        self.history = SharedStore.loadHistory()
        self.lastFeedTimestamp = history.last(where: { $0.source == .claudeCodeStatusLine })?.observedAt
        self.bridgeStatus = StatusLineBridge.status()
        renderMenuBarImage()
    }

    func start() {
        guard loopTask == nil else { return }
        // Keep the Claude Code status-line feed working after a rename or move of the app.
        if StatusLineBridge.repairIfTargetMissing() { refreshBridgeStatus() }
        // Make widgets pick up the current build and data after launch or an update.
        WallpaperBackdrop.refreshIfNeeded()
        WidgetCenter.shared.reloadAllTimelines()
        // Refresh requests from the widgets' refresh button.
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let model = Unmanaged<AppModel>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in await model.handleWidgetRefreshRequest() }
            },
            PulseSignal.refreshName as CFString, nil, .deliverImmediately)
        // Rebuild the frosted backdrop when the wallpaper or Space changes.
        let nc = NSWorkspace.shared.notificationCenter
        spaceObserver = nc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in WallpaperBackdrop.refreshIfNeeded() }
        }
        loopTask = Task { [weak self] in
            await self?.refresh(userInitiated: false)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30 * 1_000_000_000)
                await self?.tick()
            }
        }
    }

    /// Every 30 s: pick up status-line data, poll the endpoint when due,
    /// and re-evaluate time-based alerts.
    private func tick() async {
        WallpaperBackdrop.refreshIfNeeded()   // cheap unless the wallpaper changed
        let due = Date() >= nextEndpointAttempt
            && Date().timeIntervalSince(state.lastAttempt ?? .distantPast) >= Double(settings.refreshMinutes * 60)
        if due {
            await refresh(userInitiated: false)
        } else if ingestStatusLineFeed() {
            recompute()
        } else {
            NotificationManager.shared.evaluate(state: state, settings: settings)
        }
    }

    func refresh(userInitiated: Bool) async {
        guard !isRefreshing else { return }
        // Avoid hammering the endpoint with repeated clicks.
        if userInitiated && Date().timeIntervalSince(lastRefreshRequest) < 20 { return }
        lastRefreshRequest = Date()
        isRefreshing = true
        defer { isRefreshing = false }

        _ = ingestStatusLineFeed()

        if settings.useAccountEndpoint {
            var rateLimited = false
            if case .rateLimited = state.status { rateLimited = true }
            if Date() >= nextEndpointAttempt || (userInitiated && !rateLimited) {
                state.lastAttempt = Date()
                await fetchFromEndpoint()
            }
        } else {
            state.status = .disabled
        }
        recompute()
    }

    private func fetchFromEndpoint() async {
        if cachedToken == nil || cachedToken!.isExpired {
            switch ClaudeCodeCredentials.load() {
            case .success(let t): cachedToken = t; state.subscription = t.subscriptionType
            case .failure(.notFound): state.status = .credentialsMissing; return
            case .failure(.expired): cachedToken = nil; state.status = .credentialsExpired; return
            case .failure(.accessDenied): state.status = .keychainAccessDenied; return
            case .failure(.malformed): state.status = .unexpectedResponse; return
            }
        }
        guard let token = cachedToken else { return }
        do {
            let snap = try await client.fetch(accessToken: token.accessToken)
            record(snap)
            state.status = .ok
            state.lastSuccessfulRefresh = snap.observedAt
            backoff = 0
            nextEndpointAttempt = .distantPast
        } catch let e as AccountUsageClient.FetchError {
            switch e {
            case .unauthorized:
                cachedToken = nil            // re-read the Keychain next time
                state.status = .unauthorized
                scheduleBackoff(min: 300)
            case .rateLimited(let after):
                let wait = max(after ?? 0, nextBackoff(min: 300))
                nextEndpointAttempt = Date().addingTimeInterval(wait)
                state.status = .rateLimited(retryAt: nextEndpointAttempt)
            case .server(let code):
                state.status = .server(code: code); scheduleBackoff(min: 120)
            case .network(let m):
                state.status = .network(message: m); scheduleBackoff(min: 60)
            case .unexpected:
                state.status = .unexpectedResponse; scheduleBackoff(min: 600)
            }
        } catch {
            state.status = .network(message: error.localizedDescription); scheduleBackoff(min: 60)
        }
    }

    private func nextBackoff(min: TimeInterval) -> TimeInterval {
        backoff = backoff == 0 ? min : Swift.min(backoff * 2, 3600)
        return backoff
    }

    private func scheduleBackoff(min: TimeInterval) {
        nextEndpointAttempt = Date().addingTimeInterval(nextBackoff(min: min))
    }

    /// Reads the latest snapshot written by the status-line bridge, if new.
    @discardableResult
    private func ingestStatusLineFeed() -> Bool {
        guard let snap = StatusLineBridge.latestFeedSnapshot() else { return false }
        if let last = lastFeedTimestamp, snap.observedAt <= last { return false }
        lastFeedTimestamp = snap.observedAt
        record(snap)
        state.lastSuccessfulRefresh = max(state.lastSuccessfulRefresh ?? .distantPast, snap.observedAt)
        return true
    }

    private func record(_ snap: UsageSnapshot) {
        history = HistoryPolicy.appending(snap, to: history)
        SharedStore.saveHistory(history)
    }

    /// Rebuilds analysis from the newest server observation and pushes it everywhere.
    private func recompute() {
        let latest = history.max(by: { $0.observedAt < $1.observedAt })
        var newState = UsageAnalytics.buildState(latest: latest, history: history, previous: state)
        newState.lastAttempt = state.lastAttempt
        let changed = newState != state
        state = newState
        SharedStore.saveState(state)
        renderMenuBarImage()
        if changed { WidgetCenter.shared.reloadAllTimelines() }
        NotificationManager.shared.evaluate(state: state, settings: settings)
    }

    /// Widget button: refresh (respecting rate limits) and always redraw the widgets.
    func handleWidgetRefreshRequest() async {
        await refresh(userInitiated: true)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Status-line bridge

    func installBridge() {
        do {
            try StatusLineBridge.install()
            bridgeMessage = "Installed. Claude Code will feed limits to Pacer on its next status-line update. A backup of settings.json was saved next to it."
        } catch {
            bridgeMessage = "Could not update ~/.claude/settings.json: \(error.localizedDescription)"
        }
        bridgeStatus = StatusLineBridge.status()
    }

    func uninstallBridge() {
        do {
            try StatusLineBridge.uninstall()
            bridgeMessage = "Removed. Your previous status line (if any) was restored."
        } catch {
            bridgeMessage = "Could not update ~/.claude/settings.json: \(error.localizedDescription)"
        }
        bridgeStatus = StatusLineBridge.status()
    }

    func refreshBridgeStatus() { bridgeStatus = StatusLineBridge.status() }

    // MARK: History management

    func clearHistory() {
        history = []
        SharedStore.saveHistory([])
        state = .empty
        SharedStore.saveState(state)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await refresh(userInitiated: true) }
    }

    var historyCount: Int { history.count }

    // MARK: Launch at login

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                bridgeMessage = "Launch at login: \(error.localizedDescription)"
            }
            objectWillChange.send()
        }
    }

    // MARK: Menu bar icon

    func renderMenuBarImage() {
        let view = PulseRings(session: state.sessionFraction, weekly: state.weeklyFraction,
                              daily: nil, lineWidthRatio: 0.16, glow: false)
            .frame(width: 18, height: 18)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let img = renderer.nsImage {
            img.size = NSSize(width: 18, height: 18)
            img.isTemplate = false
            menuBarImage = img
        }
    }

    var menuBarTitle: String {
        switch settings.menuBarDisplay {
        case .session: return Formatting.percent(state.session?.usedPercent)
        case .weekly: return Formatting.percent(state.weekly?.usedPercent)
        case .both: return "\(Formatting.percent(state.session?.usedPercent)) · \(Formatting.percent(state.weekly?.usedPercent))"
        case .iconOnly: return ""
        }
    }
}
