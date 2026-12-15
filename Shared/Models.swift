import Foundation

// MARK: - Raw, server-reported data

/// Where a usage observation came from. Every source listed here reports
/// values computed by Anthropic's servers — Pulse never synthesises limits.
enum UsageSource: String, Codable, Sendable, CaseIterable {
    /// The account usage endpoint used by Claude Code's `/usage` command.
    case accountEndpoint
    /// The documented `rate_limits` object Claude Code passes to status-line commands.
    case claudeCodeStatusLine

    var label: String {
        switch self {
        case .accountEndpoint: return "Account usage endpoint"
        case .claudeCodeStatusLine: return "Claude Code status line"
        }
    }

    var shortLabel: String {
        switch self {
        case .accountEndpoint: return "Account"
        case .claudeCodeStatusLine: return "Claude Code"
        }
    }
}

/// One rate-limit window as reported by the server.
struct LimitWindow: Codable, Equatable, Sendable {
    /// Percentage of the window consumed, 0–100 (server value, may exceed 100).
    var utilization: Double
    /// Exact reset time reported by the server, if any.
    var resetsAt: Date?
}

/// A single observation of the account's limits at a point in time.
struct UsageSnapshot: Codable, Equatable, Sendable, Identifiable {
    var id: Date { observedAt }
    var observedAt: Date
    var source: UsageSource
    var fiveHour: LimitWindow?
    var sevenDay: LimitWindow?
    /// Optional per-model weekly windows, shown only when the server sends them.
    var sevenDayOpus: LimitWindow?
    var sevenDaySonnet: LimitWindow?

    func sameValues(as other: UsageSnapshot) -> Bool {
        fiveHour == other.fiveHour && sevenDay == other.sevenDay
    }
}

// MARK: - Refresh status

enum FetchStatus: Codable, Equatable, Sendable {
    case neverRefreshed
    case ok
    case disabled
    case credentialsMissing
    case credentialsExpired
    case keychainAccessDenied
    case unauthorized
    case rateLimited(retryAt: Date)
    case network(message: String)
    case server(code: Int)
    case unexpectedResponse

    var isError: Bool {
        switch self {
        case .ok, .neverRefreshed, .disabled: return false
        default: return true
        }
    }

    var userMessage: String {
        switch self {
        case .neverRefreshed: return "Not refreshed yet"
        case .ok: return "Up to date"
        case .disabled: return "Account endpoint disabled in Settings"
        case .credentialsMissing: return "Claude Code sign-in not found. Install Claude Code and run `claude` once to sign in."
        case .credentialsExpired: return "Claude Code's sign-in has expired. Open Claude Code (run `claude`) to refresh it — Pacer never refreshes it itself."
        case .keychainAccessDenied: return "Keychain access was denied. Click Refresh and choose “Always Allow”."
        case .unauthorized: return "The server rejected the sign-in (401/403). Open Claude Code to sign in again."
        case .rateLimited(let at):
            let f = DateFormatter(); f.timeStyle = .short
            return "Rate limited by the server. Next attempt at \(f.string(from: at))."
        case .network(let m): return "Network problem: \(m)"
        case .server(let c): return "Server error (HTTP \(c)). Will retry."
        case .unexpectedResponse: return "Anthropic's usage data arrived in a format Pacer doesn't recognise (the endpoint is undocumented and may have changed). Check for a Pacer update. Installing the Claude Code status-line feed in Settings › Data keeps limits updating meanwhile."
        }
    }
}

// MARK: - Derived metrics

enum WindowKind: String, Codable, Sendable {
    case session, weekly

    var duration: TimeInterval {
        switch self {
        case .session: return 5 * 3600
        case .weekly: return 7 * 24 * 3600
        }
    }

    var title: String {
        switch self {
        case .session: return "5-hour session"
        case .weekly: return "Weekly"
        }
    }
}

enum Confidence: String, Codable, Sendable {
    /// Too little elapsed time or too few samples to say anything about pace.
    case insufficient
    /// Based on the window-average rate only.
    case windowAverage
    /// Backed by several recent measurements.
    case measured
}

/// Metrics for one window. Fields marked "server" come straight from the
/// server; everything else is derived arithmetic on those values.
struct WindowAnalysis: Codable, Equatable, Sendable {
    var kind: WindowKind
    var usedPercent: Double                 // server
    var resetsAt: Date?                     // server
    var observedAt: Date
    var windowStart: Date?                  // resetsAt − window length
    var elapsedFraction: Double?            // 0…1
    var expectedPercentAtEvenPace: Double?  // elapsedFraction × 100
    var paceRatio: Double?                  // used / expected
    var averageRatePerHour: Double?         // used / elapsed hours (whole window)
    var recentRatePerHour: Double?          // slope over recent samples
    var recentRateBasis: String?
    var projectedAtReset: Double?
    var projectedExhaustion: Date?          // only set if before reset
    var confidence: Confidence

    var remainingPercent: Double { max(0, 100 - usedPercent) }

    /// Rate used for projections: recent measurement for the session window,
    /// whole-window average for the weekly window (it includes nights/idle time).
    var projectionRatePerHour: Double? {
        switch kind {
        case .session: return recentRatePerHour ?? averageRatePerHour
        case .weekly: return averageRatePerHour
        }
    }
}

/// Per-day activity, estimated from observed increases in weekly utilisation.
struct DailyUsage: Codable, Equatable, Sendable, Identifiable {
    var id: Date { day }
    var day: Date                 // local start of day
    var consumedPercent: Double   // % of the weekly allowance
    var samples: Int
    /// True if a gap in observations (Pulse not running) may have moved
    /// activity between days.
    var hasGaps: Bool
}

/// Today's estimate. Never an official quota — Claude has no daily limit.
struct TodayEstimate: Codable, Equatable, Sendable {
    var consumedPercent: Double
    /// Even-pace budget: weekly % remaining at the start of today ÷ days left.
    var evenPaceBudgetPercent: Double?
    var hasGaps: Bool
    var samples: Int

    var budgetFraction: Double? {
        guard let b = evenPaceBudgetPercent, b > 0.01 else { return nil }
        return consumedPercent / b
    }
}

struct SeriesPoint: Codable, Equatable, Sendable, Identifiable {
    var id: Date { date }
    var date: Date
    var value: Double
}

struct Recommendation: Codable, Equatable, Sendable, Identifiable {
    enum Severity: Int, Codable, Sendable, Comparable {
        case info = 0, positive = 1, caution = 2, warning = 3, critical = 4
        static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }

        var symbol: String {
            switch self {
            case .info: return "info.circle.fill"
            case .positive: return "checkmark.circle.fill"
            case .caution: return "exclamationmark.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .critical: return "exclamationmark.octagon.fill"
            }
        }
    }

    var id: String
    var severity: Severity
    var title: String
    var detail: String
    /// The measurements this advice is based on, shown to the user.
    var basis: String
}

/// Everything the UI and widgets need, written by the app after each refresh.
struct PulseState: Codable, Equatable, Sendable {
    var latest: UsageSnapshot?
    var lastSuccessfulRefresh: Date?
    var lastAttempt: Date?
    var status: FetchStatus = .neverRefreshed
    var session: WindowAnalysis?
    var weekly: WindowAnalysis?
    var today: TodayEstimate?
    var daily: [DailyUsage] = []
    var weeklySeries: [SeriesPoint] = []
    var sessionSeries: [SeriesPoint] = []
    var recommendations: [Recommendation] = []
    var subscription: String?

    static let empty = PulseState()

    var topRecommendation: Recommendation? { recommendations.first }

    /// Age of the newest server-reported data.
    func dataAge(now: Date = Date()) -> TimeInterval? {
        guard let t = latest?.observedAt else { return nil }
        return now.timeIntervalSince(t)
    }
}
