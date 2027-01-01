import XCTest
@testable import MouseHover

final class TargetClassificationTests: XCTestCase {
    func testSecureFieldRolesBlocked() {
        XCTAssertTrue(TargetClassification.isSecureRole("AXSecureTextField", subrole: ""))
        XCTAssertTrue(TargetClassification.isSecureRole("AXTextField", subrole: "AXSecureTextField"))
        XCTAssertFalse(TargetClassification.isSecureRole("AXButton", subrole: ""))
    }

    func testTextInputRolesBlocked() {
        for role in ["AXTextField", "AXTextArea", "AXSearchField"] {
            XCTAssertTrue(
                TargetClassification.shouldBlockWorkflow(role: role, subrole: "", hasFileURL: false, insideSecureField: false),
                role
            )
        }
    }

    func testFinderFileLabelWithFileURLAllowed() {
        XCTAssertFalse(
            TargetClassification.shouldBlockWorkflow(role: "AXTextField", subrole: "", hasFileURL: true, insideSecureField: false)
        )
    }

    func testInsideSecureFieldAlwaysBlocked() {
        XCTAssertTrue(
            TargetClassification.shouldBlockWorkflow(role: "AXStaticText", subrole: "", hasFileURL: false, insideSecureField: true)
        )
        XCTAssertTrue(
            TargetClassification.shouldBlockWorkflow(role: "AXStaticText", subrole: "", hasFileURL: true, insideSecureField: true)
        )
    }

    func testButtonsAndLinksAllowed() {
        XCTAssertFalse(
            TargetClassification.shouldBlockWorkflow(role: "AXButton", subrole: "", hasFileURL: false, insideSecureField: false)
        )
        XCTAssertFalse(
            TargetClassification.shouldBlockWorkflow(role: "AXLink", subrole: "", hasFileURL: false, insideSecureField: false)
        )
        XCTAssertFalse(
            TargetClassification.shouldBlockWorkflow(role: "AXStaticText", subrole: "", hasFileURL: false, insideSecureField: false)
        )
        XCTAssertTrue(TargetClassification.buttonRoles.contains("AXButton"))
        XCTAssertTrue(TargetClassification.buttonRoles.contains("AXMenuButton"))
    }
}
