import Foundation
import SwiftUI

enum MenuBarDisplay: String, CaseIterable, Identifiable {
    case session, weekly, both, iconOnly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .session: return "Session %"
        case .weekly: return "Weekly %"
        case .both: return "Session + weekly"
        case .iconOnly: return "Rings only"
        }
    }
}

/// User preferences (no secrets) stored in UserDefaults.
final class AppSettings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var refreshMinutes: Int { didSet { d.set(refreshMinutes, forKey: "refreshMinutes") } }
    @Published var useAccountEndpoint: Bool { didSet { d.set(useAccountEndpoint, forKey: "useAccountEndpoint") } }
    @Published var menuBarDisplay: MenuBarDisplay { didSet { d.set(menuBarDisplay.rawValue, forKey: "menuBarDisplay") } }

    @Published var notificationsEnabled: Bool { didSet { d.set(notificationsEnabled, forKey: "notificationsEnabled") } }
    @Published var sessionThresholds: Set<Int> { didSet { d.set(Array(sessionThresholds), forKey: "sessionThresholds") } }
    @Published var weeklyThresholds: Set<Int> { didSet { d.set(Array(weeklyThresholds), forKey: "weeklyThresholds") } }
    @Published var notifyPace: Bool { didSet { d.set(notifyPace, forKey: "notifyPace") } }
    @Published var notifySessionReset: Bool { didSet { d.set(notifySessionReset, forKey: "notifySessionReset") } }
    @Published var sessionResetLeadMinutes: Int { didSet { d.set(sessionResetLeadMinutes, forKey: "sessionResetLeadMinutes") } }
    @Published var notifyWeeklyReset: Bool { didSet { d.set(notifyWeeklyReset, forKey: "notifyWeeklyReset") } }

    /// Anonymous crash reports: nil until the user answers the one-time opt-in.
    @Published var crashReportingConsent: Bool? {
        didSet {
            if let c = crashReportingConsent { d.set(c, forKey: "crashReportingConsent") }
            else { d.removeObject(forKey: "crashReportingConsent") }
            CrashReporting.apply(consent: crashReportingConsent)
        }
    }

    static let thresholdOptions = [70, 85, 95]

    init() {
        d.register(defaults: [
            "refreshMinutes": 5,
            "useAccountEndpoint": true,
            "menuBarDisplay": MenuBarDisplay.session.rawValue,
            "notificationsEnabled": true,
            "sessionThresholds": [70, 85, 95],
            "weeklyThresholds": [70, 85, 95],
            "notifyPace": true,
            "notifySessionReset": true,
            "sessionResetLeadMinutes": 10,
            "notifyWeeklyReset": false,
        ])
        refreshMinutes = max(2, d.integer(forKey: "refreshMinutes"))
        useAccountEndpoint = d.bool(forKey: "useAccountEndpoint")
        menuBarDisplay = MenuBarDisplay(rawValue: d.string(forKey: "menuBarDisplay") ?? "") ?? .session
        notificationsEnabled = d.bool(forKey: "notificationsEnabled")
        sessionThresholds = Set((d.array(forKey: "sessionThresholds") as? [Int]) ?? [70, 85, 95])
        weeklyThresholds = Set((d.array(forKey: "weeklyThresholds") as? [Int]) ?? [70, 85, 95])
        notifyPace = d.bool(forKey: "notifyPace")
        notifySessionReset = d.bool(forKey: "notifySessionReset")
        sessionResetLeadMinutes = max(1, d.integer(forKey: "sessionResetLeadMinutes"))
        notifyWeeklyReset = d.bool(forKey: "notifyWeeklyReset")
        crashReportingConsent = d.object(forKey: "crashReportingConsent") as? Bool
    }

    func binding(for threshold: Int, weekly: Bool) -> Binding<Bool> {
        Binding(
            get: { weekly ? self.weeklyThresholds.contains(threshold) : self.sessionThresholds.contains(threshold) },
            set: { on in
                if weekly {
                    if on { self.weeklyThresholds.insert(threshold) } else { self.weeklyThresholds.remove(threshold) }
                } else {
                    if on { self.sessionThresholds.insert(threshold) } else { self.sessionThresholds.remove(threshold) }
                }
            })
    }
}
