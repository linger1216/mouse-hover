import XCTest
@testable import MouseHover

final class ChangelogTests: XCTestCase {
    func testKnownVersionContentIsShortAndLocalized() {
        let zh = Changelog.content(for: "0.1.0", language: .chinese)
        let en = Changelog.content(for: "0.1.0", language: .english)
        XCTAssertFalse(zh.isEmpty)
        XCTAssertFalse(en.isEmpty)
        XCTAssertNotEqual(zh, en)
        XCTAssertTrue(zh.contains("全局"))
        XCTAssertTrue(en.contains("shortcut"))
        XCTAssertLessThan(zh.split(separator: "\n").count, 6)
        XCTAssertLessThan(en.split(separator: "\n").count, 6)
    }

    func testUnknownVersionFallback() {
        XCTAssertEqual(Changelog.content(for: "9.9.9", language: .chinese), "• 问题修复与体验优化")
        XCTAssertEqual(Changelog.content(for: "9.9.9", language: .english), "• Bug fixes and improvements")
    }

    func testShouldShowOncePerVersion() {
        let suite = "ChangelogTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(Changelog.shouldShow(currentVersion: "0.1.0", defaults: defaults))
        Changelog.markShown(version: "0.1.0", defaults: defaults)
        XCTAssertFalse(Changelog.shouldShow(currentVersion: "0.1.0", defaults: defaults))
        XCTAssertTrue(Changelog.shouldShow(currentVersion: "0.1.1", defaults: defaults))
    }
}
