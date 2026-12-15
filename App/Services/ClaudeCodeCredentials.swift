import Foundation
import Security

/// Read-only access to the OAuth sign-in that Claude Code stores in the
/// macOS Keychain. Pulse never writes, copies, logs or refreshes these
/// credentials; the access token is held in memory only for API calls.
enum ClaudeCodeCredentials {
    static let keychainService = "Claude Code-credentials"

    struct Token {
        let accessToken: String
        let expiresAt: Date?
        let subscriptionType: String?

        var isExpired: Bool {
            guard let expiresAt else { return false }
            return expiresAt.timeIntervalSinceNow < 60
        }
    }

    enum LoadError: Error, Equatable {
        case notFound
        case accessDenied
        case malformed
        case expired
    }

    /// Loads the current token. May show the system Keychain prompt the first time.
    static func load() -> Result<Token, LoadError> {
        let data: Data
        switch readKeychain() {
        case .success(let d): data = d
        case .failure(.notFound):
            // Some installations keep credentials in a file instead of the Keychain.
            let file = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/.credentials.json")
            guard let d = try? Data(contentsOf: file) else { return .failure(.notFound) }
            data = d
        case .failure(let e): return .failure(e)
        }
        guard let token = parse(data) else { return .failure(.malformed) }
        if token.isExpired { return .failure(.expired) }
        return .success(token)
    }

    private static func readKeychain() -> Result<Data, LoadError> {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let d = item as? Data else { return .failure(.malformed) }
            return .success(d)
        case errSecItemNotFound:
            return .failure(.notFound)
        case errSecAuthFailed, errSecUserCanceled, errSecInteractionNotAllowed:
            return .failure(.accessDenied)
        default:
            return .failure(.accessDenied)
        }
    }

    /// Parses `{"claudeAiOauth": {"accessToken": …, "expiresAt": <ms>, "subscriptionType": …}}`.
    static func parse(_ data: Data) -> Token? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else { return nil }
        var expires: Date?
        if let ms = oauth["expiresAt"] as? Double {
            expires = Date(timeIntervalSince1970: ms > 1e11 ? ms / 1000 : ms)
        } else if let ms = oauth["expiresAt"] as? Int {
            let v = Double(ms)
            expires = Date(timeIntervalSince1970: v > 1e11 ? v / 1000 : v)
        }
        return Token(accessToken: token, expiresAt: expires,
                     subscriptionType: oauth["subscriptionType"] as? String)
    }
}
