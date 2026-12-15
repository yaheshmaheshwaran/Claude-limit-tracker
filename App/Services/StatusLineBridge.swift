import Foundation

/// Optional bridge to Claude Code's documented status-line feed.
///
/// When installed, Claude Code runs `ClaudePulse --statusline-ingest` on each
/// status-line update. Pulse extracts only the `rate_limits` object (server
/// values), saves it locally, then runs the user's previous status-line command
/// (if any) with the same input so their status line keeps working.
enum StatusLineBridge {
    static let ingestFlag = "--statusline-ingest"
    static let chainFlag = "--chain"
    private static let originalKey = "bridge.originalStatusLine"
    private static let hadOriginalKey = "bridge.hadOriginalStatusLine"

    static var feedURL: URL { SharedStore.appSupportDirectory.appendingPathComponent("statusline-feed.json") }
    static var settingsURL: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/settings.json")
    }

    // MARK: Ingest (runs inside Claude Code's status-line process)

    static func runIngest(arguments: [String]) -> Int32 {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        var summary = ""
        if let snap = parseStatusLine(input, observedAt: Date()) {
            try? FileManager.default.createDirectory(at: SharedStore.appSupportDirectory, withIntermediateDirectories: true)
            if let data = try? SharedStore.encoder.encode(snap) {
                try? data.write(to: feedURL, options: .atomic)
            }
            var parts: [String] = []
            if let f = snap.fiveHour { parts.append("5h \(Int(f.utilization.rounded()))%") }
            if let w = snap.sevenDay { parts.append("7d \(Int(w.utilization.rounded()))%") }
            summary = parts.joined(separator: " · ")
        }

        if let i = arguments.firstIndex(of: chainFlag), i + 1 < arguments.count,
           let d = Data(base64Encoded: arguments[i + 1]),
           let cmd = String(data: d, encoding: .utf8), !cmd.isEmpty {
            return runChained(command: cmd, input: input)
        }
        if !summary.isEmpty { print("Pacer " + summary) }
        return 0
    }

    private static func runChained(command: String, input: Data) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        let stdin = Pipe()
        p.standardInput = stdin
        do { try p.run() } catch { return 1 }
        stdin.fileHandleForWriting.write(input)
        try? stdin.fileHandleForWriting.close()
        p.waitUntilExit()
        return p.terminationStatus
    }

    /// Extracts `rate_limits.five_hour` / `seven_day` (`used_percentage`, `resets_at` epoch seconds).
    static func parseStatusLine(_ data: Data, observedAt: Date) -> UsageSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rl = root["rate_limits"] as? [String: Any] else { return nil }
        func win(_ key: String) -> LimitWindow? {
            guard let o = rl[key] as? [String: Any],
                  let pct = (o["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
            return LimitWindow(utilization: pct, resetsAt: AccountUsageClient.parseDate(o["resets_at"]))
        }
        let five = win("five_hour"), seven = win("seven_day")
        guard five != nil || seven != nil else { return nil }
        return UsageSnapshot(observedAt: observedAt, source: .claudeCodeStatusLine, fiveHour: five, sevenDay: seven)
    }

    static func latestFeedSnapshot() -> UsageSnapshot? {
        guard let d = try? Data(contentsOf: feedURL) else { return nil }
        return try? SharedStore.decoder.decode(UsageSnapshot.self, from: d)
    }

    // MARK: Install / uninstall

    enum Status: Equatable {
        case notInstalled
        case installed
        case installedElsewhere   // installed, but pointing to an older copy of the app
        case claudeCodeNotFound
    }

    static var executablePath: String { Bundle.main.executablePath ?? "" }

    static func status() -> Status {
        guard FileManager.default.fileExists(atPath: settingsURL.deletingLastPathComponent().path) else { return .claudeCodeNotFound }
        guard let cmd = (readSettings()["statusLine"] as? [String: Any])?["command"] as? String,
              cmd.contains(ingestFlag) else { return .notInstalled }
        return cmd.contains(executablePath) ? .installed : .installedElsewhere
    }

    /// Re-points an installed bridge whose app copy no longer exists, e.g. after the
    /// rename from "Claude Pulse.app" to "Pacer.app" or after the app was moved.
    /// Leaves it alone while the other copy still exists. Returns true if repaired.
    @discardableResult
    static func repairIfTargetMissing() -> Bool {
        guard status() == .installedElsewhere,
              let cmd = (readSettings()["statusLine"] as? [String: Any])?["command"] as? String,
              let target = installedExecutable(in: cmd),
              !FileManager.default.fileExists(atPath: target) else { return false }
        return (try? install()) != nil
    }

    /// Extracts the executable path from `'<path>' --statusline-ingest …`.
    static func installedExecutable(in command: String) -> String? {
        guard let flag = command.range(of: " " + ingestFlag) else { return nil }
        var quoted = String(command[..<flag.lowerBound])
        guard quoted.count >= 2, quoted.hasPrefix("'"), quoted.hasSuffix("'") else { return nil }
        quoted.removeFirst(); quoted.removeLast()
        return quoted.replacingOccurrences(of: "'\\''", with: "'")
    }

    static func install() throws {
        var settings = readSettings()
        let existing = settings["statusLine"] as? [String: Any]
        let existingCommand = existing?["command"] as? String

        // Remember the user's own status line (unless it is already ours).
        if let existing, !(existingCommand ?? "").contains(ingestFlag) {
            let data = try JSONSerialization.data(withJSONObject: existing)
            UserDefaults.standard.set(data, forKey: originalKey)
            UserDefaults.standard.set(true, forKey: hadOriginalKey)
        } else if existing == nil {
            UserDefaults.standard.removeObject(forKey: originalKey)
            UserDefaults.standard.set(false, forKey: hadOriginalKey)
        }

        var command = shellQuote(executablePath) + " " + ingestFlag
        if let original = originalStatusLine(), let oc = original["command"] as? String, !oc.isEmpty {
            command += " \(chainFlag) " + Data(oc.utf8).base64EncodedString()
        }
        var newLine: [String: Any] = ["type": "command", "command": command]
        if let original = originalStatusLine() {
            for key in ["padding", "refreshInterval", "hideVimModeIndicator"] { newLine[key] = original[key] }
        }
        settings["statusLine"] = newLine
        try writeSettings(settings)
    }

    static func uninstall() throws {
        var settings = readSettings()
        if UserDefaults.standard.bool(forKey: hadOriginalKey), let original = originalStatusLine() {
            settings["statusLine"] = original
        } else {
            settings.removeValue(forKey: "statusLine")
        }
        try writeSettings(settings)
        UserDefaults.standard.removeObject(forKey: originalKey)
        UserDefaults.standard.removeObject(forKey: hadOriginalKey)
    }

    private static func originalStatusLine() -> [String: Any]? {
        guard let d = UserDefaults.standard.data(forKey: originalKey) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }

    private static func readSettings() -> [String: Any] {
        guard let d = try? Data(contentsOf: settingsURL),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }

    private static func writeSettings(_ settings: [String: Any]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: settingsURL.path) {
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = settingsURL.deletingLastPathComponent().appendingPathComponent("settings.json.claudepulse-backup-\(stamp)")
            try? fm.copyItem(at: settingsURL, to: backup)
        }
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .withoutEscapingSlashes])
        try data.write(to: settingsURL, options: .atomic)
    }

    private static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
