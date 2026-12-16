import Foundation

/// Removes personal details from text before it can leave the Mac in a crash report.
/// Kept free of any Sentry types so it can be unit-tested on its own.
enum PrivacyScrubber {
    /// Replaces the home-folder path (it contains the macOS user name) with "~",
    /// and redacts anything that looks like a bearer token or an Anthropic key.
    static func scrub(_ text: String?, home: String = NSHomeDirectory()) -> String? {
        guard var s = text else { return nil }
        if home.count > 1 {
            s = s.replacingOccurrences(of: home, with: "~")
            // Paths inside file URLs appear percent-encoded (e.g. a space as %20).
            if let encoded = home.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed), encoded != home {
                s = s.replacingOccurrences(of: encoded, with: "~")
            }
        }
        s = s.replacingOccurrences(of: #"(?i)bearer\s+[A-Za-z0-9._~+/=\-]+"#, with: "Bearer [redacted]",
                                   options: .regularExpression)
        s = s.replacingOccurrences(of: #"sk-ant-[A-Za-z0-9._\-]+"#, with: "[redacted]", options: .regularExpression)
        return s
    }
}
