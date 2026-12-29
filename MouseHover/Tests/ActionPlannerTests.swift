import XCTest
@testable import MouseHover

final class ActionPlannerTests: XCTestCase {
    private let file = HoverTarget(path: "/tmp/a.pdf", isDirectory: false)
    private let folder = HoverTarget(path: "/tmp/Dir", isDirectory: true)
    private let other = HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "other:button")

    func testDoubleClickModeInFinder() {
        XCTAssertEqual(ActionPlanner.plan(action: .doubleClick, target: file, frontmostBundleID: "com.apple.finder"), .finderFileOpen)
        XCTAssertEqual(ActionPlanner.plan(action: .doubleClick, target: folder, frontmostBundleID: "com.apple.finder"), .finderFolderNavigate)
        XCTAssertEqual(ActionPlanner.plan(action: .doubleClick, target: other, frontmostBundleID: "com.apple.finder"), .singleClick)
    }

    func testDoubleClickModeInOtherApps() {
        XCTAssertEqual(ActionPlanner.plan(action: .doubleClick, target: file, frontmostBundleID: "com.apple.TextEdit"), .doubleClick)
        XCTAssertEqual(ActionPlanner.plan(action: .doubleClick, target: folder, frontmostBundleID: "com.apple.TextEdit"), .doubleClick)
        XCTAssertEqual(ActionPlanner.plan(action: .doubleClick, target: other, frontmostBundleID: "com.apple.TextEdit"), .singleClick)
    }

    func testRightClickModeAlwaysRightClick() {
        for target in [file, folder, other] {
            XCTAssertEqual(ActionPlanner.plan(action: .rightClick, target: target, frontmostBundleID: "com.apple.finder"), .rightClick)
            XCTAssertEqual(ActionPlanner.plan(action: .rightClick, target: target, frontmostBundleID: "com.apple.TextEdit"), .rightClick)
        }
    }
}
