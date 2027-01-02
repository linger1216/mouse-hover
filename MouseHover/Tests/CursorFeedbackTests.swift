import AppKit
import XCTest
@testable import MouseHover

final class CursorFeedbackTests: XCTestCase {
    func testCGToCocoaConversion() {
        let point = CursorFeedback.cocoaPoint(fromCG: CGPoint(x: 120, y: 30), primaryScreenHeight: 1000)
        XCTAssertEqual(point, CGPoint(x: 120, y: 970))
    }

    func testNegativeCoordinateConversion() {
        let point = CursorFeedback.cocoaPoint(fromCG: CGPoint(x: -50, y: -20), primaryScreenHeight: 900)
        XCTAssertEqual(point, CGPoint(x: -50, y: 920))
    }
}
