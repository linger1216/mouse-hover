import XCTest
@testable import MouseHover

final class FlickDetectorTests: XCTestCase {
    func testDetectsThreeAlternatingRuns() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 130, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0.10))
        XCTAssertTrue(detector.add(x: 130, y: 10, time: 0.15))
        XCTAssertEqual(
            detector.lastGesture,
            FlickGesture(start: CGPoint(x: 100, y: 10), end: CGPoint(x: 130, y: 10), bounds: CGRect(x: 100, y: 10, width: 30, height: 0))
        )
    }

    func testTooSmallSegmentsRejected() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 108, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0.10))
        XCTAssertFalse(detector.add(x: 108, y: 10, time: 0.15))
    }

    func testSlightlySlowFlickStillTriggers() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 140, y: 10, time: 0.5))
        XCTAssertFalse(detector.add(x: 95, y: 10, time: 1.0))
        XCTAssertTrue(detector.add(x: 140, y: 10, time: 1.4))
    }

    func testVerySlowFlickExceedsWindow() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 140, y: 10, time: 0.7))
        XCTAssertFalse(detector.add(x: 95, y: 10, time: 1.6))
        XCTAssertFalse(detector.add(x: 140, y: 10, time: 2.4))
    }

    func testLargeVerticalDriftRejected() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 130, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 60, time: 0.10))
        XCTAssertFalse(detector.add(x: 130, y: 60, time: 0.15))
    }

    func testVerticalMoveResets() {
        var detector = FlickDetector(config: .standard)
        _ = detector.add(x: 100, y: 0, time: 0)
        _ = detector.add(x: 100, y: 50, time: 0.05)
        XCTAssertEqual(detector.debugRunCount, 0)
    }

    func testWideHorizontalSweepAllowedByDetector() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 0, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 250, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0.10))
        XCTAssertTrue(detector.add(x: 250, y: 10, time: 0.15))
        XCTAssertEqual(detector.lastGesture?.bounds, CGRect(x: 0, y: 10, width: 250, height: 0))
    }

    func testStrictThresholdsForNoTriggerKey() {
        var standard = FlickDetector(config: .resolve(noTriggerKey: false))
        var strict = FlickDetector(config: .resolve(noTriggerKey: true))
        let moves: [(CGFloat, TimeInterval)] = [(100, 0), (116, 0.05), (100, 0.10), (116, 0.15)]
        var standardHit = false
        var strictHit = false
        for (x, t) in moves {
            if standard.add(x: x, y: 0, time: t) { standardHit = true }
            if strict.add(x: x, y: 0, time: t) { strictHit = true }
        }
        XCTAssertTrue(standardHit)
        XCTAssertFalse(strictHit)
    }

    func testUpdateConfigResetsState() {
        var detector = FlickDetector(config: .standard)
        _ = detector.add(x: 100, y: 0, time: 0)
        _ = detector.add(x: 130, y: 0, time: 0.05)
        detector.updateConfiguration(.strict)
        XCTAssertEqual(detector.debugRunCount, 0)
        XCTAssertNil(detector.lastGesture)
    }
}
