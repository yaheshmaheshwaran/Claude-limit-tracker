import AppIntents
import Foundation

/// Cross-process signal from the widget to the app. The widget is sandboxed and cannot
/// read Claude Code's Keychain sign-in, so it asks the running app to refresh instead.
enum PulseSignal {
    static let refreshName = "com.yahesh.claudepulse.refresh-request"

    static func postRefreshRequest() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(refreshName as CFString),
                                             nil, nil, true)
    }
}

/// Used by the widgets' refresh button (also appears in Shortcuts).
struct RefreshUsageIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Claude Usage"
    static var description = IntentDescription("Asks Pacer to fetch your latest Claude usage limits.")

    func perform() async throws -> some IntentResult {
        PulseSignal.postRefreshRequest()
        // Give the app a moment to fetch and save before WidgetKit reloads this widget.
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        return .result()
    }
}
