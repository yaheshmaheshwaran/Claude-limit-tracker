import Foundation

/// Client for the account usage endpoint used by Claude Code's `/usage`.
/// Undocumented: treat every field as optional and fail safely if it changes.
struct AccountUsageClient {
    static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    /// e.g. "Pacer/1.4.0 (macOS)", taken from the bundle so it always matches the release.
    static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return "Pacer/\(version) (macOS)"
    }()

    enum FetchError: Error {
        case unauthorized
        case rateLimited(retryAfter: TimeInterval?)
        case server(Int)
        case network(String)
        case unexpected
    }

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral   // no cookies, no cache, no credential storage
        c.timeoutIntervalForRequest = 20
        c.timeoutIntervalForResource = 30
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.urlCredentialStorage = nil
        return URLSession(configuration: c)
    }()

    func fetch(accessToken: String, now: Date = Date()) async throws -> UsageSnapshot {
        var req = URLRequest(url: Self.endpoint)
        req.httpMethod = "GET"
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw FetchError.network((error as NSError).localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw FetchError.unexpected }
        switch http.statusCode {
        case 200: break
        case 401, 403: throw FetchError.unauthorized
        case 429:
            let ra = http.value(forHTTPHeaderField: "Retry-After").flatMap { TimeInterval($0) }
            throw FetchError.rateLimited(retryAfter: ra)
        default: throw FetchError.server(http.statusCode)
        }
        guard let snap = Self.parse(data, observedAt: now) else { throw FetchError.unexpected }
        return snap
    }

    /// Parses `{"five_hour": {"utilization": 42.0, "resets_at": "ISO-8601"}, "seven_day": {...}, ...}`.
    static func parse(_ data: Data, observedAt: Date) -> UsageSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let five = window(root["five_hour"])
        let seven = window(root["seven_day"])
        guard five != nil || seven != nil else { return nil }
        return UsageSnapshot(observedAt: observedAt, source: .accountEndpoint,
                             fiveHour: five, sevenDay: seven,
                             sevenDayOpus: window(root["seven_day_opus"]),
                             sevenDaySonnet: window(root["seven_day_sonnet"]))
    }

    static func window(_ any: Any?) -> LimitWindow? {
        guard let obj = any as? [String: Any],
              let util = (obj["utilization"] as? NSNumber)?.doubleValue, util.isFinite else { return nil }
        return LimitWindow(utilization: util, resetsAt: parseDate(obj["resets_at"]))
    }

    static func parseDate(_ any: Any?) -> Date? {
        if let n = any as? NSNumber {
            let v = n.doubleValue
            return Date(timeIntervalSince1970: v > 1e11 ? v / 1000 : v)
        }
        guard let s = any as? String, !s.isEmpty else { return nil }
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: s) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        if let d = f2.date(from: s) { return d }
        // Microsecond precision ("2026-12-15T09:00:00.123456+00:00") — trim to milliseconds.
        if let dot = s.firstIndex(of: "."),
           let tz = s[dot...].firstIndex(where: { $0 == "+" || $0 == "-" || $0 == "Z" }) {
            let frac = String(s[s.index(after: dot)..<tz].prefix(3))
            let head = String(s[..<dot])
            let zone = String(s[tz...])
            return f1.date(from: head + "." + frac + zone)
        }
        return nil
    }
}
