import XCTest

/// What crash reports may never contain: the user's home path (it holds their
/// macOS user name) and anything that looks like a credential.
final class PrivacyTests: XCTestCase {
    func testReplacesHomeFolderPath() {
        XCTAssertEqual(PrivacyScrubber.scrub("/Users/alice/Applications/Pacer.app/Contents/MacOS/Pacer", home: "/Users/alice"),
                       "~/Applications/Pacer.app/Contents/MacOS/Pacer")
        XCTAssertEqual(PrivacyScrubber.scrub("failed to read /Users/alice/.claude/settings.json and /Users/alice/x", home: "/Users/alice"),
                       "failed to read ~/.claude/settings.json and ~/x")
    }

    func testReplacesPercentEncodedHomeInFileURLs() {
        XCTAssertEqual(PrivacyScrubber.scrub("file:///Users/John%20Smith/Library/x.json", home: "/Users/John Smith"),
                       "file://~/Library/x.json")
    }

    func testRedactsBearerTokens() {
        XCTAssertEqual(PrivacyScrubber.scrub("Authorization: Bearer abc.DEF-123_x/+=", home: "/Users/a"),
                       "Authorization: Bearer [redacted]")
        XCTAssertEqual(PrivacyScrubber.scrub("bearer   tok", home: "/Users/a"), "Bearer [redacted]")
    }

    func testRedactsAnthropicKeys() {
        XCTAssertEqual(PrivacyScrubber.scrub("using sk-ant-oat01-AbC_d-ef9 now", home: "/Users/a"), "using [redacted] now")
    }

    func testLeavesOrdinaryTextAlone() {
        XCTAssertNil(PrivacyScrubber.scrub(nil, home: "/Users/a"))
        XCTAssertEqual(PrivacyScrubber.scrub("Fatal error: index out of range", home: "/Users/a"),
                       "Fatal error: index out of range")
        XCTAssertEqual(PrivacyScrubber.scrub("/System/Library/Frameworks/AppKit", home: "/"),
                       "/System/Library/Frameworks/AppKit", "a root home must not rewrite every path")
    }
}
