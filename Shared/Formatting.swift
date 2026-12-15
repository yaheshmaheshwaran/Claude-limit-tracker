import Foundation

enum Formatting {
    static func percent(_ v: Double?, digits: Int = 0) -> String {
        guard let v, v.isFinite else { return "—" }
        return String(format: "%.\(digits)f%%", v)
    }

    /// "2h 14m", "3d 4h", "12m", "45s"
    static func duration(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d > 0 { return h > 0 ? "\(d)d \(h)h" : "\(d)d" }
        if h > 0 { return m > 0 ? "\(h)h \(m)m" : "\(h)h" }
        if m > 0 { return "\(m)m" }
        return "\(s)s"
    }

    static func countdown(to date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        let t = date.timeIntervalSince(now)
        return t <= 0 ? "now" : duration(t)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateStyle = .none; f.timeStyle = .short; return f
    }()
    private static let dayTimeFormatter: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEE j:mm"); return f
    }()
    private static let fullFormatter: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEE d MMM j:mm"); return f
    }()

    /// "14:30" if today, otherwise "Thu 14:30".
    static func resetTime(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        if Calendar.current.isDate(date, inSameDayAs: now) { return timeFormatter.string(from: date) }
        if date.timeIntervalSince(now) < 6 * 86400 { return dayTimeFormatter.string(from: date) }
        return fullFormatter.string(from: date)
    }

    static func fullDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return fullFormatter.string(from: date)
    }

    static func ago(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "never" }
        let t = now.timeIntervalSince(date)
        if t < 45 { return "just now" }
        return duration(t) + " ago"
    }

    static func ratePerHour(_ r: Double?) -> String {
        guard let r else { return "—" }
        return String(format: r < 10 ? "%.1f%%/h" : "%.0f%%/h", r)
    }

    static func ratePerDay(_ perHour: Double?) -> String {
        guard let r = perHour else { return "—" }
        let d = r * 24
        return String(format: d < 10 ? "%.1f%%/day" : "%.0f%%/day", d)
    }
}
