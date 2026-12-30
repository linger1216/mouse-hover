import CoreGraphics
import XCTest
@testable import MouseHover

final class TriggerKeyMatcherTests: XCTestCase {
    func testEmptyRequirementAlwaysSatisfied() {
        XCTAssertTrue(TriggerKeyMatcher.isSatisfied(required: [], flags: []))
        XCTAssertTrue(TriggerKeyMatcher.isSatisfied(required: [], flags: [.maskCommand]))
    }

    func testOptionOnly() {
        XCTAssertTrue(TriggerKeyMatcher.isSatisfied(required: [.option], flags: [.maskAlternate]))
        XCTAssertFalse(TriggerKeyMatcher.isSatisfied(required: [.option], flags: []))
        XCTAssertFalse(TriggerKeyMatcher.isSatisfied(required: [.option], flags: [.maskCommand]))
    }

    func testRequiresAllConfiguredModifiers() {
        let required: ModifierSet = [.option, .command]
        XCTAssertTrue(TriggerKeyMatcher.isSatisfied(required: required, flags: [.maskAlternate, .maskCommand]))
        XCTAssertFalse(TriggerKeyMatcher.isSatisfied(required: required, flags: [.maskAlternate]))
        XCTAssertFalse(TriggerKeyMatcher.isSatisfied(required: required, flags: [.maskCommand]))
    }

    func testExtraModifiersDoNotBlockMatch() {
        // 子集语义：配置的修饰键全部按住即可，额外修饰键不影响。
        XCTAssertTrue(
            TriggerKeyMatcher.isSatisfied(
                required: [.option],
                flags: [.maskAlternate, .maskCommand, .maskShift]
            )
        )
        XCTAssertTrue(
            TriggerKeyMatcher.isSatisfied(
                required: [.control, .shift],
                flags: [.maskControl, .maskShift, .maskAlternate]
            )
        )
    }

    func testReleasingAnyConfiguredModifierCancelsMatch() {
        let required: ModifierSet = [.option, .command]
        var flags: CGEventFlags = [.maskAlternate, .maskCommand]
        XCTAssertTrue(TriggerKeyMatcher.isSatisfied(required: required, flags: flags))
        flags.remove(.maskAlternate)
        XCTAssertFalse(TriggerKeyMatcher.isSatisfied(required: required, flags: flags))
    }

    func testNonModifierFlagsIgnored() {
        XCTAssertTrue(
            TriggerKeyMatcher.isSatisfied(required: [.shift], flags: [.maskShift, .maskSecondaryFn, .maskAlphaShift])
        )
    }

    func testModifierSetFromFlagsFiltersSupported() {
        let set = ModifierSet(flags: [.maskAlternate, .maskCommand, .maskSecondaryFn, .maskAlphaShift])
        XCTAssertEqual(set, [.option, .command])
    }

    func testDisplayLabel() {
        XCTAssertEqual(ModifierSet([]).displayLabel, "无")
        XCTAssertEqual(ModifierSet([.option]).displayLabel, "⌥ Option")
        XCTAssertEqual(ModifierSet([.option, .command]).displayLabel, "⌥⌘ Option+Command")
        XCTAssertEqual(ModifierSet([.control, .shift]).displayLabel, "⌃⇧ Control+Shift")
    }

    func testStrictMatchingRejectsExtraModifiers() {
        XCTAssertTrue(TriggerKeyMatcher.isSatisfied(required: [.option], flags: [.maskAlternate], strict: true))
        XCTAssertFalse(TriggerKeyMatcher.isSatisfied(required: [.option], flags: [.maskAlternate, .maskCommand], strict: true))
        XCTAssertTrue(TriggerKeyMatcher.isSatisfied(required: [], flags: [.maskCommand], strict: true))
        XCTAssertFalse(TriggerKeyMatcher.isSatisfied(required: [.option, .command], flags: [.maskAlternate], strict: true))
    }
}
