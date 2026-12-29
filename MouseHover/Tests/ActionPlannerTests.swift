import XCTest
@testable import MouseHover

final class ActionPlannerTests: XCTestCase {
    private let file = HoverTarget(path: "/tmp/a.pdf", isDirectory: false)
    private let folder = HoverTarget(path: "/tmp/Dir", isDirectory: true)
    private let other = HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "other:button")

    func testDefaultActionsPerTarget() {
        let actions = TargetActions.default
        XCTAssertEqual(ActionPlanner.action(for: file, actions: actions), .doubleClick)
        XCTAssertEqual(ActionPlanner.action(for: folder, actions: actions), .doubleClick)
        XCTAssertEqual(ActionPlanner.action(for: other, actions: actions), .singleClick)
        XCTAssertEqual(ActionPlanner.plan(target: file, actions: actions), .doubleClick)
        XCTAssertEqual(ActionPlanner.plan(target: folder, actions: actions), .doubleClick)
        XCTAssertEqual(ActionPlanner.plan(target: other, actions: actions), .singleClick)
    }

    func testCustomActionsPerTarget() {
        let actions = TargetActions(file: .singleClick, folder: .rightClick, other: .doubleClick)
        XCTAssertEqual(ActionPlanner.plan(target: file, actions: actions), .singleClick)
        XCTAssertEqual(ActionPlanner.plan(target: folder, actions: actions), .rightClick)
        XCTAssertEqual(ActionPlanner.plan(target: other, actions: actions), .doubleClick)
    }

    func testLegacyActionMigration() {
        XCTAssertEqual(TargetActions.legacy(from: .doubleClick), .default)
        XCTAssertEqual(TargetActions.legacy(from: nil), .default)
        XCTAssertEqual(
            TargetActions.legacy(from: .rightClick),
            TargetActions(file: .rightClick, folder: .rightClick, other: .rightClick)
        )
    }
}
