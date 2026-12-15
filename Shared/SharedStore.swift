import Foundation

/// Reads and writes Pulse's cached state and history in the App Group
/// container shared by the app and the widget extension. Contains no secrets.
enum SharedStore {
    /// Injected at build time from the APP_GROUP_ID build setting.
    static var appGroupID: String? {
        (Bundle.main.object(forInfoDictionaryKey: "PulseAppGroup") as? String)
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The shared container, or nil if the App Group entitlement is unavailable
    /// (for example when the app is signed without a development team).
    static var groupContainer: URL? {
        guard let id = appGroupID else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    /// Private fallback for the main app when the group container is unavailable.
    static var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("ClaudePulse", isDirectory: true)
    }

    static var directory: URL {
        let dir = groupContainer?.appendingPathComponent("ClaudePulse", isDirectory: true) ?? appSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var isUsingSharedContainer: Bool { groupContainer != nil }

    /// Blurred wallpaper image used as the widgets' frosted-glass background.
    static var backdropURL: URL { directory.appendingPathComponent("backdrop.png") }

    private static var stateURL: URL { directory.appendingPathComponent("state.json") }
    private static var historyURL: URL { directory.appendingPathComponent("history.json") }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    // MARK: State

    static func loadState() -> PulseState {
        guard let data = try? Data(contentsOf: stateURL),
              let s = try? decoder.decode(PulseState.self, from: data) else { return .empty }
        return s
    }

    static func saveState(_ state: PulseState) {
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }

    // MARK: History

    static func loadHistory() -> [UsageSnapshot] {
        guard let data = try? Data(contentsOf: historyURL),
              let h = try? decoder.decode([UsageSnapshot].self, from: data) else { return [] }
        return h.sorted { $0.observedAt < $1.observedAt }
    }

    static func saveHistory(_ history: [UsageSnapshot]) {
        guard let data = try? encoder.encode(history) else { return }
        try? data.write(to: historyURL, options: .atomic)
    }
}

/// Pure functions that maintain the observation history.
enum HistoryPolicy {
    static let retention: TimeInterval = 35 * 24 * 3600
    /// Identical observations closer than this are collapsed.
    static let minimumUnchangedSpacing: TimeInterval = 15 * 60

    /// Appends a snapshot, keeping history sorted, de-duplicated and bounded.
    static func appending(_ snap: UsageSnapshot, to history: [UsageSnapshot], now: Date = Date()) -> [UsageSnapshot] {
        var h = history.filter { now.timeIntervalSince($0.observedAt) < retention }
        // Ignore observations we already have (same timestamp) or out-of-order duplicates.
        if h.contains(where: { abs($0.observedAt.timeIntervalSince(snap.observedAt)) < 1 }) { return h }
        if let last = h.last, last.observedAt > snap.observedAt {
            h.append(snap)
            h.sort { $0.observedAt < $1.observedAt }
            return h
        }
        // Collapse runs of identical values: keep the first and the latest of a run.
        if h.count >= 2, let last = h.last, last.sameValues(as: snap),
           h[h.count - 2].sameValues(as: snap),
           snap.observedAt.timeIntervalSince(h[h.count - 2].observedAt) < minimumUnchangedSpacing {
            h[h.count - 1] = snap
            return h
        }
        h.append(snap)
        return h
    }
}
