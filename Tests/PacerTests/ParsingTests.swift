import XCTest

/// Parsers for everything Pacer reads from outside: the account usage endpoint,
/// Claude Code's stored sign-in, and the status-line feed. These are the parts
/// most likely to break if Anthropic changes a format, so they are tested hardest.
final class ParsingTests: XCTestCase {
    private let observed = Date(timeIntervalSince1970: 1_799_990_000)

    private func json(_ s: String) -> Data { Data(s.utf8) }

    // MARK: Account usage endpoint

    func testParsesFullEndpointResponse() throws {
        let body = json("""
        {"five_hour": {"utilization": 42.5, "resets_at": "2027-01-15T08:00:00.123456+00:00"},
         "seven_day": {"utilization": 17, "resets_at": "2027-01-20T00:00:00Z"},
         "seven_day_opus": null,
         "seven_day_sonnet": {"utilization": 3.0, "resets_at": "2027-01-20T00:00:00Z"},
         "some_future_field": {"anything": true}}
        """)
        let snap = try XCTUnwrap(AccountUsageClient.parse(body, observedAt: observed))
        XCTAssertEqual(snap.source, .accountEndpoint)
        XCTAssertEqual(snap.observedAt, observed)
        XCTAssertEqual(snap.fiveHour?.utilization, 42.5)
        XCTAssertEqual(snap.sevenDay?.utilization, 17)
        XCTAssertNil(snap.sevenDayOpus)
        XCTAssertEqual(snap.sevenDaySonnet?.utilization, 3.0)
        XCTAssertEqual(try XCTUnwrap(snap.fiveHour?.resetsAt).timeIntervalSince1970, 1_800_000_000.123, accuracy: 0.001)
        XCTAssertEqual(snap.sevenDay?.resetsAt, Date(timeIntervalSince1970: 1_800_403_200))   // 2027-01-20T00:00:00Z
    }

    func testParsesResponseWithOnlyWeeklyWindow() throws {
        let body = json(#"{"five_hour": null, "seven_day": {"utilization": 60, "resets_at": null}}"#)
        let snap = try XCTUnwrap(AccountUsageClient.parse(body, observedAt: observed))
        XCTAssertNil(snap.fiveHour)
        XCTAssertEqual(snap.sevenDay?.utilization, 60)
        XCTAssertNil(snap.sevenDay?.resetsAt)
    }

    func testRejectsResponseWithoutAnyKnownWindow() {
        XCTAssertNil(AccountUsageClient.parse(json(#"{"limits": []}"#), observedAt: observed))
        XCTAssertNil(AccountUsageClient.parse(json("[]"), observedAt: observed))
        XCTAssertNil(AccountUsageClient.parse(json("not json"), observedAt: observed))
        XCTAssertNil(AccountUsageClient.parse(Data(), observedAt: observed))
    }

    func testIgnoresWindowWhoseUtilizationIsNotANumber() {
        let body = json(#"{"five_hour": {"utilization": "42%"}, "seven_day": {"resets_at": "2027-01-20T00:00:00Z"}}"#)
        XCTAssertNil(AccountUsageClient.parse(body, observedAt: observed),
                     "A renamed or retyped field must fail safely, not produce a wrong number")
    }

    func testParseDateFormats() throws {
        let expected = Date(timeIntervalSince1970: 1_800_000_000)   // 2027-01-15T08:00:00Z
        XCTAssertEqual(AccountUsageClient.parseDate("2027-01-15T08:00:00Z"), expected)
        XCTAssertEqual(AccountUsageClient.parseDate("2027-01-15T10:00:00+02:00"), expected)
        XCTAssertEqual(AccountUsageClient.parseDate("2027-01-15T08:00:00.000Z"), expected)
        XCTAssertEqual(try XCTUnwrap(AccountUsageClient.parseDate("2027-01-15T08:00:00.123456+00:00")).timeIntervalSince(expected), 0.123, accuracy: 0.001)
        XCTAssertEqual(AccountUsageClient.parseDate(NSNumber(value: 1_800_000_000)), expected, "epoch seconds")
        XCTAssertEqual(AccountUsageClient.parseDate(NSNumber(value: 1_800_000_000_000.0)), expected, "epoch milliseconds")
        XCTAssertNil(AccountUsageClient.parseDate(""))
        XCTAssertNil(AccountUsageClient.parseDate("tomorrow"))
        XCTAssertNil(AccountUsageClient.parseDate(nil))
    }

    func testUserAgentNamesPacer() {
        XCTAssertTrue(AccountUsageClient.userAgent.hasPrefix("Pacer/"))
        XCTAssertTrue(AccountUsageClient.userAgent.hasSuffix("(macOS)"))
    }

    // MARK: Claude Code credentials

    func testParsesCredentialsWithMillisecondExpiry() throws {
        let data = json(#"{"claudeAiOauth": {"accessToken": "tok-123", "refreshToken": "never-used", "expiresAt": 1800000000000, "subscriptionType": "max"}}"#)
        let token = try XCTUnwrap(ClaudeCodeCredentials.parse(data))
        XCTAssertEqual(token.accessToken, "tok-123")
        XCTAssertEqual(token.expiresAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(token.subscriptionType, "max")
    }

    func testParsesCredentialsWithSecondExpiryAndNoSubscription() throws {
        let token = try XCTUnwrap(ClaudeCodeCredentials.parse(json(#"{"claudeAiOauth": {"accessToken": "t", "expiresAt": 1800000000}}"#)))
        XCTAssertEqual(token.expiresAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertNil(token.subscriptionType)
    }

    func testRejectsMalformedCredentials() {
        XCTAssertNil(ClaudeCodeCredentials.parse(json(#"{"claudeAiOauth": {"accessToken": ""}}"#)))
        XCTAssertNil(ClaudeCodeCredentials.parse(json(#"{"claudeAiOauth": {}}"#)))
        XCTAssertNil(ClaudeCodeCredentials.parse(json(#"{"other": {"accessToken": "t"}}"#)))
        XCTAssertNil(ClaudeCodeCredentials.parse(json("garbage")))
    }

    func testTokenExpiry() {
        let past = ClaudeCodeCredentials.Token(accessToken: "t", expiresAt: Date().addingTimeInterval(-10), subscriptionType: nil)
        let almost = ClaudeCodeCredentials.Token(accessToken: "t", expiresAt: Date().addingTimeInterval(30), subscriptionType: nil)
        let later = ClaudeCodeCredentials.Token(accessToken: "t", expiresAt: Date().addingTimeInterval(3600), subscriptionType: nil)
        let unknown = ClaudeCodeCredentials.Token(accessToken: "t", expiresAt: nil, subscriptionType: nil)
        XCTAssertTrue(past.isExpired)
        XCTAssertTrue(almost.isExpired, "treated as expired within a minute of expiry")
        XCTAssertFalse(later.isExpired)
        XCTAssertFalse(unknown.isExpired)
    }

    // MARK: Status-line feed

    func testParsesStatusLineRateLimits() throws {
        let data = json(#"{"model": {"id": "x"}, "rate_limits": {"five_hour": {"used_percentage": 12, "resets_at": 1800000000}, "seven_day": {"used_percentage": 55.5, "resets_at": 1800403200}}}"#)
        let snap = try XCTUnwrap(StatusLineBridge.parseStatusLine(data, observedAt: observed))
        XCTAssertEqual(snap.source, .claudeCodeStatusLine)
        XCTAssertEqual(snap.fiveHour, LimitWindow(utilization: 12, resetsAt: Date(timeIntervalSince1970: 1_800_000_000)))
        XCTAssertEqual(snap.sevenDay?.utilization, 55.5)
    }

    func testStatusLineWithoutRateLimitsIsIgnored() {
        XCTAssertNil(StatusLineBridge.parseStatusLine(json(#"{"model": {"id": "x"}}"#), observedAt: observed))
        XCTAssertNil(StatusLineBridge.parseStatusLine(json(#"{"rate_limits": {}}"#), observedAt: observed))
        XCTAssertNil(StatusLineBridge.parseStatusLine(Data(), observedAt: observed))
    }

    // MARK: Status-line bridge command

    func testExtractsInstalledExecutableFromCommand() {
        XCTAssertEqual(StatusLineBridge.installedExecutable(in: "'/Applications/Pacer.app/Contents/MacOS/Pacer' --statusline-ingest"),
                       "/Applications/Pacer.app/Contents/MacOS/Pacer")
        XCTAssertEqual(StatusLineBridge.installedExecutable(in: "'/Applications/Claude Pulse.app/Contents/MacOS/Claude Pulse' --statusline-ingest --chain ZWNobyBoaQ=="),
                       "/Applications/Claude Pulse.app/Contents/MacOS/Claude Pulse")
        XCTAssertEqual(StatusLineBridge.installedExecutable(in: #"'/Users/a/It'\''s here/Pacer' --statusline-ingest"#),
                       "/Users/a/It's here/Pacer")
    }

    func testIgnoresCommandsThatAreNotOurs() {
        XCTAssertNil(StatusLineBridge.installedExecutable(in: "~/.claude/statusline.sh"))
        XCTAssertNil(StatusLineBridge.installedExecutable(in: "/usr/local/bin/pacer --statusline-ingest"))
    }

    // MARK: Status messages

    func testErrorClassification() {
        XCTAssertFalse(FetchStatus.ok.isError)
        XCTAssertFalse(FetchStatus.neverRefreshed.isError)
        XCTAssertFalse(FetchStatus.disabled.isError)
        XCTAssertTrue(FetchStatus.unexpectedResponse.isError)
        XCTAssertTrue(FetchStatus.server(code: 500).isError)
        XCTAssertTrue(FetchStatus.unexpectedResponse.userMessage.contains("update"),
                      "users must be told to update when the format changes")
    }
}
