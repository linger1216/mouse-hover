import CoreGraphics
import XCTest
@testable import MouseHover

final class HoverMonitorTests: XCTestCase {
    private final class FakeResolver: HoverTargetResolving {
        private let lock = NSLock()
        private var handler: (CGPoint) -> HoverResolution

        init(_ handler: @escaping (CGPoint) -> HoverResolution = { _ in HoverResolution(target: nil, bundleID: nil, isInactiveWindow: false) }) {
            self.handler = handler
        }

        func set(_ handler: @escaping (CGPoint) -> HoverResolution) {
            lock.lock()
            self.handler = handler
            lock.unlock()
        }

        func resolveHover(at point: CGPoint) -> HoverResolution {
            lock.lock()
            let handler = self.handler
            lock.unlock()
            return handler(point)
        }
    }

    private final class FakeOpener: HoverActionPerforming {
        private let lock = NSLock()
        private var plans: [HoverGesture] = []

        func perform(plan: HoverGesture, at point: CGPoint) {
            lock.lock()
            plans.append(plan)
            lock.unlock()
        }

        var performed: [HoverGesture] {
            lock.lock()
            defer { lock.unlock() }
            return plans
        }

        func count(_ plan: HoverGesture) -> Int {
            performed.filter { $0 == plan }.count
        }
    }

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: SettingsStore!
    private var resolver: FakeResolver!
    private var opener: FakeOpener!
    private var lastPoint = CGPoint(x: 10, y: 10)
    private var frontmostBundleID = "com.test.app"
    private var cursorFeedbackPoints: [CGPoint] = []
    private var monitor: HoverMonitor!

    override func setUp() {
        super.setUp()
        suiteName = "HoverMonitorTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        store = SettingsStore(defaults: defaults)
        store.triggerModifiers = []
        store.hoverDelayMs = 100
        store.effectiveBundleIDs = ["com.test.app"]
        resolver = FakeResolver()
        opener = FakeOpener()
        lastPoint = CGPoint(x: 10, y: 10)
        frontmostBundleID = "com.test.app"
        cursorFeedbackPoints = []
        monitor = HoverMonitor(
            store: store,
            resolver: resolver,
            opener: opener,
            frontmostBundleIDProvider: { [weak self] in self?.frontmostBundleID },
            flagsProvider: { [] },
            leftMouseDownProvider: { false },
            mouseLocationProvider: { [weak self] in self?.lastPoint ?? .zero },
            cursorFeedback: { [weak self] point in self?.cursorFeedbackPoints.append(point) }
        )
    }

    override func tearDown() {
        monitor?.stop()
        defaults.removePersistentDomain(forName: suiteName)
        monitor = nil
        opener = nil
        resolver = nil
        store = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func fileResolution(bundleID: String = "com.test.app", path: String = "/tmp", frame: CGRect? = nil) -> HoverResolution {
        HoverResolution(
            target: HoverTarget(path: path, isDirectory: false),
            bundleID: bundleID,
            isInactiveWindow: false,
            frame: frame
        )
    }

    private func otherResolution(id: String = "other:button") -> HoverResolution {
        HoverResolution(
            target: HoverTarget(path: "", isDirectory: false, kind: .other, identifier: id),
            bundleID: "com.test.app",
            isInactiveWindow: false
        )
    }

    private func postMove(to point: CGPoint) {
        lastPoint = point
        guard let event = CGEvent(
            mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: point,
            mouseButton: .left
        ) else { return }
        monitor.handleEvent(type: .mouseMoved, event: event)
    }

    private func spin(_ interval: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(interval))
    }

    func testFiresGestureAfterHoverDelay() {
        resolver.set { [unowned self] _ in self.fileResolution() }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testEffectiveScopeAndAllApps() {
        store.effectiveBundleIDs = ["com.apple.finder"]
        resolver.set { [unowned self] _ in self.fileResolution(bundleID: "com.test.app") }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.45)
        XCTAssertEqual(opener.performed, [])

        store.effectiveAllApps = true
        postMove(to: CGPoint(x: 31, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testPauseSuppressesAndResumeRestores() {
        resolver.set { [unowned self] _ in self.fileResolution() }
        monitor.pause(for: 5)
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.45)
        XCTAssertEqual(opener.performed, [])

        monitor.resume()
        postMove(to: CGPoint(x: 30, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testSlideCancelsPendingTarget() {
        resolver.set { point in
            if point.x == 10 {
                return HoverResolution(
                    target: HoverTarget(path: "/tmp", isDirectory: false),
                    bundleID: "com.test.app",
                    isInactiveWindow: false
                )
            }
            return HoverResolution(target: nil, bundleID: "com.test.app", isInactiveWindow: false)
        }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.05)
        postMove(to: CGPoint(x: 40, y: 10))
        spin(0.45)
        XCTAssertEqual(opener.performed, [])

        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testInactiveWindowActivatesAndOptionalContinuation() {
        store.activateInactiveWindow = true
        store.effectiveBundleIDs = ["com.other.app"]
        store.continueActionAfterActivation = true
        frontmostBundleID = "com.other.app"

        let inactive = HoverResolution(
            target: HoverTarget(path: "", isDirectory: false, kind: .inactiveWindow, identifier: "window:test"),
            bundleID: "com.other.app",
            isInactiveWindow: true
        )
        let active = HoverResolution(
            target: HoverTarget(path: "/tmp", isDirectory: false),
            bundleID: "com.other.app",
            isInactiveWindow: false
        )
        var calls = 0
        resolver.set { _ in
            calls += 1
            return calls == 1 ? inactive : active
        }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.9)
        XCTAssertEqual(opener.performed, [.activateWindow, .doubleClick])
    }

    func testPerAppOverrideActionAndDisabled() {
        resolver.set { [unowned self] _ in self.fileResolution() }
        store.setActionOverride(.singleClick, for: "com.test.app")
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed, [.singleClick])

        store.setActionOverride(.disabled, for: "com.test.app")
        postMove(to: CGPoint(x: 30, y: 10))
        spin(0.5)
        XCTAssertEqual(opener.performed, [.singleClick])
    }

    func testGlobalHotkeyTogglesEnabledAndIgnoresAutorepeatAndRecording() {
        store.setHotkey(Hotkey(keyCode: 4, modifiers: [.option, .command]))
        XCTAssertTrue(store.enabled)

        let press = CGEvent(keyboardEventSource: nil, virtualKey: 4, keyDown: true)!
        press.flags = [.maskAlternate, .maskCommand]
        monitor.handleEvent(type: .keyDown, event: press)
        XCTAssertFalse(store.enabled)

        // 自动重复与录制状态不触发
        press.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        monitor.handleEvent(type: .keyDown, event: press)
        XCTAssertFalse(store.enabled)

        press.setIntegerValueField(.keyboardEventAutorepeat, value: 0)
        store.isRecordingHotkey = true
        monitor.handleEvent(type: .keyDown, event: press)
        XCTAssertFalse(store.enabled)

        store.isRecordingHotkey = false
        monitor.handleEvent(type: .keyDown, event: press)
        XCTAssertTrue(store.enabled)

        // 多余修饰键不匹配
        press.flags = [.maskAlternate, .maskCommand, .maskShift]
        monitor.handleEvent(type: .keyDown, event: press)
        XCTAssertTrue(store.enabled)
    }

    func testFlickTriggersInFlickMode() {
        store.triggerMode = .flick
        resolver.set { [unowned self] _ in self.fileResolution() }
        postMove(to: CGPoint(x: 100, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        postMove(to: CGPoint(x: 95, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        spin(0.5)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testFlickModeDoesNotTriggerOnDwell() {
        store.triggerMode = .flick
        resolver.set { [unowned self] _ in self.fileResolution() }
        postMove(to: CGPoint(x: 100, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed, [])
    }

    func testDwellModeIgnoresFlick() {
        store.triggerMode = .dwell
        resolver.set { [unowned self] _ in self.fileResolution() }
        postMove(to: CGPoint(x: 100, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        postMove(to: CGPoint(x: 95, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        spin(0.6)
        // 停留模式不因滑动立即触发；停下后只触发一次
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testBothModeFlickTriggers() {
        store.triggerMode = .both
        resolver.set { [unowned self] _ in self.fileResolution() }
        postMove(to: CGPoint(x: 100, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        postMove(to: CGPoint(x: 95, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        spin(0.5)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testPerTargetHoverDelay() {
        store.hoverDelayMs = 100
        store.fileHoverDelayMs = 500
        resolver.set { [unowned self] _ in self.fileResolution() }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.4)
        XCTAssertEqual(opener.performed, [])
        spin(0.4)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testSafeModeAddsExtraDelayForOtherElements() {
        store.hoverDelayMs = 100
        store.safeMode = true
        resolver.set { [unowned self] _ in self.otherResolution(id: "other:a") }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.3)
        XCTAssertEqual(opener.performed, [])
        spin(0.4)
        XCTAssertEqual(opener.performed, [.singleClick])

        store.safeMode = false
        resolver.set { [unowned self] _ in self.otherResolution(id: "other:b") }
        postMove(to: CGPoint(x: 40, y: 10))
        spin(0.35)
        XCTAssertEqual(opener.performed, [.singleClick, .singleClick])
    }

    func testFlickMustStayWithinTargetFrame() {
        store.triggerMode = .flick
        // 目标宽度 20pt，滑动跨度 45pt 超出（含 6pt 边距）→ 不触发
        resolver.set { [unowned self] _ in
            self.fileResolution(path: "/tmp", frame: CGRect(x: 100, y: 0, width: 20, height: 20))
        }
        let moves: [CGPoint] = [
            CGPoint(x: 100, y: 10), CGPoint(x: 140, y: 10),
            CGPoint(x: 95, y: 10), CGPoint(x: 140, y: 10)
        ]
        moves.forEach { postMove(to: $0) }
        spin(0.5)
        XCTAssertEqual(opener.performed, [])

        // 目标足够宽（文件夹图标 64x64）→ 同一目标内滑动触发
        resolver.set { [unowned self] _ in
            self.fileResolution(path: "/tmp", frame: CGRect(x: 95, y: 0, width: 64, height: 64))
        }
        moves.forEach { postMove(to: $0) }
        spin(0.5)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testWideSwipeWithinListRowTriggers() {
        store.triggerMode = .flick
        resolver.set { [unowned self] _ in
            self.fileResolution(path: "/tmp", frame: CGRect(x: 251, y: 165, width: 749, height: 20))
        }
        // 列表行高只有 20pt，水平滑动 160pt 仍应触发
        postMove(to: CGPoint(x: 300, y: 175))
        postMove(to: CGPoint(x: 420, y: 175))
        postMove(to: CGPoint(x: 260, y: 175))
        postMove(to: CGPoint(x: 420, y: 175))
        spin(0.5)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testFlickEndingOnAnotherRowRejected() {
        store.triggerMode = .flick
        resolver.set { [unowned self] _ in
            self.fileResolution(path: "/tmp", frame: CGRect(x: 251, y: 165, width: 749, height: 20))
        }
        postMove(to: CGPoint(x: 300, y: 175))
        postMove(to: CGPoint(x: 420, y: 175))
        postMove(to: CGPoint(x: 260, y: 175))
        postMove(to: CGPoint(x: 420, y: 195))
        spin(0.5)
        XCTAssertEqual(opener.performed, [])
    }

    func testFlickSurvivesSubsequentMouseMove() {
        store.triggerMode = .flick
        resolver.set { [unowned self] _ in
            self.fileResolution(path: "/tmp", frame: CGRect(x: 0, y: -20, width: 300, height: 60))
        }
        postMove(to: CGPoint(x: 100, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        postMove(to: CGPoint(x: 95, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        postMove(to: CGPoint(x: 145, y: 10))
        spin(0.5)
        XCTAssertEqual(opener.performed, [.doubleClick])
    }

    func testFlickDoesNotRefireSameTargetUntilChanged() {
        store.triggerMode = .flick
        resolver.set { [unowned self] _ in self.fileResolution(path: "/tmp") }
        let flickMoves: [CGPoint] = [
            CGPoint(x: 100, y: 10), CGPoint(x: 140, y: 10),
            CGPoint(x: 95, y: 10), CGPoint(x: 140, y: 10)
        ]
        flickMoves.forEach { postMove(to: $0) }
        spin(0.5)
        XCTAssertEqual(opener.performed.count, 1)

        // 冷却时间过后，同一目标继续滑动不重复触发
        spin(1.0)
        flickMoves.forEach { postMove(to: $0) }
        spin(0.4)
        XCTAssertEqual(opener.performed.count, 1)

        // 切换到不同目标后重新允许滑动触发
        resolver.set { [unowned self] _ in self.fileResolution(path: "/Users") }
        postMove(to: CGPoint(x: 140, y: 60))
        spin(0.3)
        flickMoves.forEach { postMove(to: $0) }
        spin(0.4)
        XCTAssertEqual(opener.performed.count, 2)
    }

    func testFeedbackNotificationAndCursorAnimationOnlyWhenEnabled() {
        var notifications = 0
        let token = NotificationCenter.default.addObserver(forName: .mouseHoverDidFire, object: nil, queue: .main) { _ in
            notifications += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }

        store.feedbackEnabled = true
        resolver.set { [unowned self] _ in self.fileResolution(path: "/tmp") }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed.count, 1)
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(cursorFeedbackPoints, [CGPoint(x: 10, y: 10)])

        store.feedbackEnabled = false
        resolver.set { [unowned self] _ in self.fileResolution(path: "/Users") }
        postMove(to: CGPoint(x: 40, y: 10))
        spin(0.6)
        XCTAssertEqual(opener.performed.count, 2)
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(cursorFeedbackPoints, [CGPoint(x: 10, y: 10)])
    }

    func testFlickAlsoShowsCursorFeedback() {
        store.triggerMode = .flick
        resolver.set { [unowned self] _ in
            self.fileResolution(path: "/tmp", frame: CGRect(x: 0, y: -20, width: 300, height: 60))
        }
        postMove(to: CGPoint(x: 100, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        postMove(to: CGPoint(x: 95, y: 10))
        postMove(to: CGPoint(x: 140, y: 10))
        spin(0.5)
        XCTAssertEqual(opener.performed, [.doubleClick])
        XCTAssertEqual(cursorFeedbackPoints, [CGPoint(x: 140, y: 10)])
    }

    func testDiagnosticsRecordResolveAndFire() {
        resolver.set { [unowned self] _ in self.fileResolution(path: "/tmp") }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(0.6)
        let diagnostics = monitor.diagnostics
        XCTAssertTrue(diagnostics.lastResolveSummary.contains("file"))
        XCTAssertTrue(diagnostics.lastResolveSummary.contains("/tmp"))
        XCTAssertTrue(diagnostics.lastFireSummary.contains("file"))
        XCTAssertGreaterThanOrEqual(diagnostics.lastResolveMs, 0)
        XCTAssertGreaterThanOrEqual(diagnostics.tapDisabledCount, 0)
    }

    func testAutoRepeatFiresMultipleTimesWhileStationary() {
        store.autoRepeatIntervalMs = 200
        let target = HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "toolbar:返回", autoRepeat: true)
        resolver.set { _ in
            HoverResolution(target: target, bundleID: "com.test.app", isInactiveWindow: false)
        }
        postMove(to: CGPoint(x: 10, y: 10))
        spin(1.0)
        XCTAssertTrue(opener.count(.singleClick) >= 2)
    }
}
