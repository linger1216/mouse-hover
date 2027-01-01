import XCTest
@testable import MouseHover

final class HoverStateMachineTests: XCTestCase {
    private let file = HoverTarget(path: "/tmp/a.pdf", isDirectory: false)
    private let folder = HoverTarget(path: "/tmp/Dir", isDirectory: true)

    private func makeMachine(delay: TimeInterval = 0.3, cooldown: TimeInterval = 1.0) -> HoverStateMachine {
        HoverStateMachine(config: .init(hoverDelay: delay, cooldown: cooldown))
    }

    func testHoverSchedulesThenFires() {
        var machine = makeMachine()
        let actions = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(actions, [.schedule(deadline: 100.3, target: file)])
        XCTAssertNil(machine.timerFired(at: 100.2))
        XCTAssertEqual(machine.timerFired(at: 100.3), .fire(file))
    }

    func testNoScheduleWithoutModifiers() {
        var machine = makeMachine()
        let actions = machine.handle(.mouseOnTarget(file, modifiersSatisfied: false, now: 100))
        XCTAssertEqual(actions, [])
        XCTAssertNil(machine.timerFired(at: 100.5))
    }

    func testModifierPressStartsTimerAndReleaseCancels() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: false, now: 100))
        XCTAssertEqual(
            machine.handle(.modifiers(satisfied: true, now: 101)),
            [.schedule(deadline: 101.3, target: file)]
        )
        XCTAssertEqual(machine.handle(.modifiers(satisfied: false, now: 101.1)), [.cancel])
        XCTAssertNil(machine.timerFired(at: 101.5))
    }

    func testModifierRepressReschedulesFromNewTime() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        _ = machine.handle(.modifiers(satisfied: false, now: 100.1))
        let actions = machine.handle(.modifiers(satisfied: true, now: 100.2))
        XCTAssertEqual(actions, [.schedule(deadline: 100.5, target: file)])
        XCTAssertEqual(machine.timerFired(at: 100.5), .fire(file))
    }

    func testMouseOffTargetCancels() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.handle(.mouseOffTarget(now: 100.1)), [.cancel])
        XCTAssertNil(machine.timerFired(at: 100.5))
    }

    func testDragCancels() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.handle(.dragBegan(now: 100.1)), [.cancel])
        XCTAssertNil(machine.timerFired(at: 100.5))
    }

    func testDifferentTargetNotBlockedByCooldown() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.timerFired(at: 100.3), .fire(file))

        // 立刻移动到另一个目标：不同目标不受冷却限制，可立即按悬停延迟触发
        XCTAssertEqual(machine.handle(.mouseOffTarget(now: 100.35)), [.cancel])
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(folder, modifiersSatisfied: true, now: 100.4)),
            [.schedule(deadline: 100.7, target: folder)]
        )
        XCTAssertEqual(machine.timerFired(at: 100.7), .fire(folder))
    }

    func testSameTargetReentryBlockedByCooldown() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.timerFired(at: 100.3), .fire(file))

        // 同一目标在冷却期内重新进入：不调度
        _ = machine.handle(.mouseOffTarget(now: 100.35))
        XCTAssertEqual(machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100.4)), [])
        XCTAssertNil(machine.timerFired(at: 101.0))

        // 冷却结束后的事件可重新调度
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 101.5)),
            [.schedule(deadline: 101.8, target: file)]
        )
        XCTAssertEqual(machine.timerFired(at: 101.8), .fire(file))
    }

    func testSameTargetDoesNotRefireUntilLeave() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.timerFired(at: 100.3), .fire(file))

        // 仍悬停在同一目标：移动、松开/重按、冷却结束后都不再触发
        XCTAssertEqual(machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100.5)), [])
        XCTAssertEqual(machine.handle(.modifiers(satisfied: false, now: 100.6)), [])
        XCTAssertEqual(machine.handle(.modifiers(satisfied: true, now: 100.7)), [])
        XCTAssertEqual(machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 102.0)), [])
        XCTAssertNil(machine.timerFired(at: 102.5))

        // 离开后重新悬停，可再次调度
        _ = machine.handle(.mouseOffTarget(now: 103))
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 103)),
            [.schedule(deadline: 103.3, target: file)]
        )
    }

    func testMovingToDifferentTargetReschedules() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        let actions = machine.handle(.mouseOnTarget(folder, modifiersSatisfied: true, now: 100.5))
        XCTAssertEqual(actions, [.schedule(deadline: 100.8, target: folder)])
        XCTAssertEqual(machine.timerFired(at: 100.8), .fire(folder))
    }

    func testSameTargetMoveDoesNotRestartTimer() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100.15)), [])
        XCTAssertEqual(machine.timerFired(at: 100.3), .fire(file))
    }

    func testEarlyTimerWithinToleranceStillFires() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.timerFired(at: 100.27), .fire(file))
    }

    func testCustomDelay() {
        var machine = makeMachine(delay: 0.5)
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 10)),
            [.schedule(deadline: 10.5, target: file)]
        )
        XCTAssertNil(machine.timerFired(at: 10.4))
        XCTAssertEqual(machine.timerFired(at: 10.5), .fire(file))
    }

    func testResetPendingClearsHover() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.resetPending(), .cancel)
        XCTAssertNil(machine.timerFired(at: 100.5))
    }

    func testMotionCancelsTimerAndSameTargetRestartsAfterStop() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.handle(.motionBegan(now: 100.1)), [.cancel])
        XCTAssertNil(machine.timerFired(at: 100.5))
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100.2)),
            [.schedule(deadline: 100.5, target: file)]
        )
        XCTAssertEqual(machine.timerFired(at: 100.5), .fire(file))
    }

    func testMotionAfterFireDoesNotRefireSameTarget() {
        var machine = makeMachine()
        _ = machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100))
        XCTAssertEqual(machine.timerFired(at: 100.3), .fire(file))
        XCTAssertEqual(machine.handle(.motionBegan(now: 100.4)), [])
        XCTAssertEqual(machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 100.5)), [])
        XCTAssertNil(machine.timerFired(at: 101.5))
    }

    func testPerTargetDelays() {
        var machine = HoverStateMachine(config: .init(hoverDelay: 0.3, cooldown: 1.0, fileDelay: 0.5, folderDelay: nil, otherDelay: 0.8))
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 10)),
            [.schedule(deadline: 10.5, target: file)]
        )
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(folder, modifiersSatisfied: true, now: 11)),
            [.schedule(deadline: 11.3, target: folder)]
        )
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "o"), modifiersSatisfied: true, now: 12)),
            [.schedule(deadline: 12.8, target: HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "o"))]
        )
    }

    func testSafeModeExtraDelayOnlyForOther() {
        var machine = HoverStateMachine(config: .init(hoverDelay: 0.2, cooldown: 1.0, safeModeExtraDelay: 0.3))
        let other = HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "o")
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(file, modifiersSatisfied: true, now: 10)),
            [.schedule(deadline: 10.2, target: file)]
        )
        XCTAssertEqual(
            machine.handle(.mouseOnTarget(other, modifiersSatisfied: true, now: 11)),
            [.schedule(deadline: 11.5, target: other)]
        )
        XCTAssertNil(machine.timerFired(at: 11.35))
        XCTAssertEqual(machine.timerFired(at: 11.5), .fire(other))
    }
}
