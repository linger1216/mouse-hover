import XCTest
@testable import MouseHover

final class FlickDetectorTests: XCTestCase {
    func testDetectsThreeAlternatingRuns() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 130, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0.10))
        XCTAssertTrue(detector.add(x: 130, y: 10, time: 0.15))
    }

    func testTooSmallSegmentsRejected() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 108, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0.10))
        XCTAssertFalse(detector.add(x: 108, y: 10, time: 0.15))
    }

    func testSlowFlickExceedsWindow() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 140, y: 10, time: 0.4))
        XCTAssertFalse(detector.add(x: 95, y: 10, time: 0.8))
        XCTAssertFalse(detector.add(x: 140, y: 10, time: 1.2))
    }

    func testVerticalDriftResetsGesture() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 130, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 60, time: 0.10))
        XCTAssertFalse(detector.add(x: 130, y: 60, time: 0.15))
    }

    func testLargeHorizontalSpanResetsGesture() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 0, y: 10, time: 0))
        XCTAssertFalse(detector.add(x: 250, y: 10, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 10, time: 0.10))
        XCTAssertFalse(detector.add(x: 250, y: 10, time: 0.15))
    }

    func testStrictThesholdsForNoTriggerKey() {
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
    }

    func testTighterVerticalDriftRejected() {
        var detector = FlickDetector(config: .standard)
        XCTAssertFalse(detector.add(x: 100, y: 0, time: 0))
        XCTAssertFalse(detector.add(x: 130, y: 18, time: 0.05))
        XCTAssertFalse(detector.add(x: 100, y: 20, time: 0.10))
        XCTAssertFalse(detector.add(x: 130, y: 20, time: 0.15))
    }

    func testGestureBoundsExposedAfterDetection() {
        var detector = FlickDetector(config: .standard)
        XCTAssertNil(detector.lastGestureBounds)
        _ = detector.add(x: 100, y: 10, time: 0)
        _ = detector.add(x: 130, y: 10, time: 0.05)
        _ = detector.add(x: 100, y: 10, time: 0.10)
        XCTAssertTrue(detector.add(x: 130, y: 10, time: 0.15))
        XCTAssertEqual(detector.lastGestureBounds, CGRect(x: 100, y: 10, width: 30, height: 0))
    }

    func testVerticalMoveResets() {
        var detector = FlickDetector(config: .standard)
        _ = detector.add(x: 100, y: 0, time: 0)
        _ = detector.add(x: 100, y: 50, time: 0.05)
        XCTAssertEqual(detector.debugRunCount, 0)
    }
}
