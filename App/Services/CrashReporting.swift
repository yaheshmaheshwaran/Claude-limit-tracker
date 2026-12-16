import Foundation
import Sentry

/// Opt-in crash reports and release health (active users and crash-free rate per
/// version) through Sentry.
///
/// Off until the user agrees. When on, reports carry only what is needed to fix a
/// crash: the stack trace, app version, macOS version and Mac model. Before anything
/// leaves the Mac, `scrub` removes the computer name, any user details, IP hints and
/// the user's home-folder path. No network breadcrumbs, screenshots or performance
/// traces are collected, and Pacer never puts tokens or usage numbers into reports.
enum CrashReporting {
    /// Empty in builds without a Sentry project; reporting then stays off and the
    /// opt-in is not offered.
    static var dsn: String {
        (Bundle.main.object(forInfoDictionaryKey: "SentryDSN") as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
    }

    static var isConfigured: Bool { dsn.hasPrefix("https://") }

    private(set) static var isRunning = false

    /// Starts or stops reporting to match the user's choice.
    static func apply(consent: Bool?) {
        if consent == true, isConfigured { start() } else { stop() }
    }

    private static func start() {
        guard !isRunning else { return }
        SentrySDK.start { o in
            o.dsn = dsn
            #if DEBUG
            o.environment = "debug"
            #else
            o.environment = "production"
            #endif
            // Keep Sentry's queue in Pacer's own cache folder, not the shared
            // ~/Library/Caches/io.sentry, so uninstalling removes it cleanly.
            if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
                o.cacheDirectoryPath = caches.appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.yahesh.claudepulse").path
            }
            o.sendDefaultPii = false
            o.enableAutoSessionTracking = true       // release health: active users, crash-free %
            o.enableCrashHandler = true
            o.attachStacktrace = true
            // Nothing beyond crashes and sessions.
            o.tracesSampleRate = 0
            o.enableAutoPerformanceTracing = false
            o.enableNetworkTracking = false
            o.enableNetworkBreadcrumbs = false
            o.enableCaptureFailedRequests = false
            o.enableAutoBreadcrumbTracking = false
            o.enableSwizzling = false
            // The Keychain prompt legitimately blocks for a while; not a bug to report.
            o.enableAppHangTracking = false
            o.beforeSend = { event in scrub(event) }
            o.beforeBreadcrumb = { crumb in scrub(crumb) }
        }
        isRunning = true
    }

    private static func stop() {
        guard isRunning else { return }
        SentrySDK.close()
        isRunning = false
    }

    // MARK: Privacy scrubbing

    /// Home-folder path and token redaction; see PrivacyScrubber (unit-tested).
    static func scrub(_ s: String?) -> String? { PrivacyScrubber.scrub(s) }

    static func scrub(_ event: Event) -> Event? {
        event.serverName = nil
        event.user = nil
        event.request = nil
        if var contexts = event.context {
            if var device = contexts["device"] {
                device.removeValue(forKey: "name")
                contexts["device"] = device
            }
            contexts.removeValue(forKey: "culture")
            event.context = contexts
        }
        if let m = event.message { event.message = SentryMessage(formatted: scrub(m.formatted) ?? "") }
        event.exceptions?.forEach { e in
            e.value = scrub(e.value) ?? ""
            e.stacktrace?.frames.forEach(scrub)
        }
        event.threads?.forEach { t in t.stacktrace?.frames.forEach(scrub) }
        event.debugMeta?.forEach { d in d.codeFile = scrub(d.codeFile) }
        event.breadcrumbs = event.breadcrumbs?.compactMap { scrub($0) }
        event.extra = nil
        return event
    }

    private static func scrub(_ f: Frame) {
        f.package = scrub(f.package)
        f.fileName = scrub(f.fileName)
    }

    static func scrub(_ crumb: Breadcrumb) -> Breadcrumb? {
        crumb.message = scrub(crumb.message)
        for key in crumb.data?.keys.map({ $0 }) ?? [] { crumb.setData(value: nil, key: key) }
        return crumb
    }
}
