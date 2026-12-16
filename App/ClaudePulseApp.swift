import AppKit
import SwiftUI
import UserNotifications

/// Entry point. The same binary doubles as the status-line ingest command,
/// which must exit quickly without starting any UI.
@main
enum Launcher {
    static func main() {
        let args = CommandLine.arguments
        if args.contains(StatusLineBridge.ingestFlag) {
            exit(StatusLineBridge.runIngest(arguments: args))
        }
        ClaudePulseApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    // Show banners even while Pulse is the active app.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async { NotificationCenter.default.post(name: .pulseOpenDashboard, object: nil) }
        completionHandler()
    }
}

extension Notification.Name {
    static let pulseOpenDashboard = Notification.Name("PulseOpenDashboard")
}

struct ClaudePulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var settings: AppSettings
    @StateObject private var model: AppModel
    @StateObject private var updater = AppUpdater()

    init() {
        let s = AppSettings()
        // As early as possible, so a crash during start-up is still reported (if allowed).
        CrashReporting.apply(consent: s.crashReportingConsent)
        _settings = StateObject(wrappedValue: s)
        let m = AppModel(settings: s)
        _model = StateObject(wrappedValue: m)
        Task { @MainActor in m.start() }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(model)
                .environmentObject(settings)
                .environmentObject(updater)
        } label: {
            MenuBarLabel(model: model, settings: settings)
        }
        .menuBarExtraStyle(.window)

        Window("Pacer", id: "dashboard") {
            DashboardView()
                .environmentObject(model)
                .environmentObject(settings)
                .frame(minWidth: 760, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 900, height: 780)
        .handlesExternalEvents(matching: ["dashboard"])

        Window("Pacer Settings", id: "settings") {
            SettingsView()
                .environmentObject(model)
                .environmentObject(settings)
                .environmentObject(updater)
                .frame(width: 560, height: 560)
        }
        .windowResizability(.contentSize)
    }
}

/// Menu bar label: mini rings plus the chosen percentage. Also starts the refresh loop.
struct MenuBarLabel: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 4) {
            if let img = model.menuBarImage {
                Image(nsImage: img)
            } else {
                Image(systemName: "circle.circle")
            }
            if !model.menuBarTitle.isEmpty {
                Text(model.menuBarTitle).monospacedDigit()
            }
        }
        .task { model.start() }
        .onReceive(NotificationCenter.default.publisher(for: .pulseOpenDashboard)) { _ in
            openWindow(id: "dashboard")
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
