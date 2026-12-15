import Foundation
import UserNotifications

/// Sends threshold, pace and reset alerts — each at most once per limit window.
@MainActor
final class NotificationManager {
    static let shared = NotificationManager()
    private let firedKey = "notifications.fired"
    private let lastPaceKey = "notifications.lastPace"
    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func sendTest() {
        post(id: "test-\(Date().timeIntervalSince1970)", title: "Pacer notifications are on",
             body: "You'll be alerted when limits cross your thresholds.")
    }

    func evaluate(state: PulseState, settings: AppSettings, now: Date = Date()) {
        guard settings.notificationsEnabled else { return }
        var fired = loadFired(now: now)

        if let s = state.session, let reset = s.resetsAt, reset > now {
            thresholdAlert(prefix: "session", used: s.usedPercent, reset: reset,
                           thresholds: settings.sessionThresholds, fired: &fired,
                           title: { "Session usage at \($0)%" },
                           body: "Your 5-hour allowance resets at \(Formatting.resetTime(reset, now: now)) (in \(Formatting.countdown(to: reset, now: now))).")

            let lead = TimeInterval(settings.sessionResetLeadMinutes * 60)
            let left = reset.timeIntervalSince(now)
            if settings.notifySessionReset, left <= lead, s.usedPercent >= 50 {
                let key = "sessionReset-\(bucket(reset))"
                if fired[key] == nil {
                    fired[key] = now.timeIntervalSince1970
                    post(id: key, title: "Session reset in \(Formatting.duration(left))",
                         body: "You've used \(Formatting.percent(s.usedPercent)) of this window. Save your development progress; a fresh allowance starts at \(Formatting.resetTime(reset, now: now)).")
                }
            }
        }

        if let w = state.weekly, let reset = w.resetsAt, reset > now {
            thresholdAlert(prefix: "weekly", used: w.usedPercent, reset: reset,
                           thresholds: settings.weeklyThresholds, fired: &fired,
                           title: { "Weekly usage at \($0)%" },
                           body: "Your weekly allowance resets \(Formatting.resetTime(reset, now: now)) (in \(Formatting.countdown(to: reset, now: now))).")

            if settings.notifyPace,
               let rec = state.recommendations.first(where: { ["weekly-exhaust", "weekly-spike"].contains($0.id) }) {
                let key = "pace-\(bucket(reset))-\(rec.id)"
                let last = UserDefaults.standard.double(forKey: lastPaceKey)
                if fired[key] == nil && now.timeIntervalSince1970 - last > 12 * 3600 {
                    fired[key] = now.timeIntervalSince1970
                    UserDefaults.standard.set(now.timeIntervalSince1970, forKey: lastPaceKey)
                    post(id: key, title: rec.title, body: rec.detail)
                }
            }

            if settings.notifyWeeklyReset, reset.timeIntervalSince(now) <= 3600 {
                let key = "weeklyReset-\(bucket(reset))"
                if fired[key] == nil {
                    fired[key] = now.timeIntervalSince1970
                    post(id: key, title: "Weekly limit resets within the hour",
                         body: "Resets at \(Formatting.resetTime(reset, now: now)). You've used \(Formatting.percent(w.usedPercent)) this week.")
                }
            }
        }
        saveFired(fired)
    }

    /// Posts only the highest newly crossed threshold and marks lower ones as done,
    /// so launching at 90% produces one alert, not three.
    private func thresholdAlert(prefix: String, used: Double, reset: Date, thresholds: Set<Int>,
                                fired: inout [String: Double], title: (Int) -> String, body: String) {
        let crossed = thresholds.filter { used >= Double($0) }.sorted()
        guard let highest = crossed.last else { return }
        let keys = crossed.map { "\(prefix)-\($0)-\(bucket(reset))" }
        let highestKey = "\(prefix)-\(highest)-\(bucket(reset))"
        let now = Date().timeIntervalSince1970
        if fired[highestKey] == nil {
            post(id: highestKey, title: title(highest), body: body)
        }
        for k in keys where fired[k] == nil { fired[k] = now }
    }

    private func bucket(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 600).rounded()) }

    private func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    private func loadFired(now: Date) -> [String: Double] {
        let all = (UserDefaults.standard.dictionary(forKey: firedKey) as? [String: Double]) ?? [:]
        return all.filter { now.timeIntervalSince1970 - $0.value < 9 * 86400 }
    }

    private func saveFired(_ f: [String: Double]) {
        UserDefaults.standard.set(f, forKey: firedKey)
    }
}
