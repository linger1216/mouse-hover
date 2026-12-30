import AppKit
import XCTest
@testable import MouseHover

final class HotkeyTests: XCTestCase {
    func testDisplayString() {
        let hotkey = Hotkey(keyCode: 4, modifiers: [.option, .command])
        XCTAssertEqual(hotkey.displayString, "⌥⌘H")
        XCTAssertEqual(Hotkey(keyCode: 49, modifiers: [.control]).displayString, "⌃Space")
        XCTAssertEqual(Hotkey(keyCode: 122, modifiers: [.shift]).displayString, "⇧F1")
    }

    func testValidityRequiresModifier() {
        XCTAssertFalse(Hotkey(keyCode: 4, modifiers: []).isValid)
        XCTAssertTrue(Hotkey(keyCode: 4, modifiers: [.option]).isValid)
    }

    func testMatchesExactKeyCodeAndModifiers() {
        let hotkey = Hotkey(keyCode: 4, modifiers: [.option, .command])
        XCTAssertTrue(hotkey.matches(keyCode: 4, modifiers: [.option, .command]))
        XCTAssertFalse(hotkey.matches(keyCode: 5, modifiers: [.option, .command]))
        XCTAssertFalse(hotkey.matches(keyCode: 4, modifiers: [.option]))
        XCTAssertFalse(hotkey.matches(keyCode: 4, modifiers: [.option, .command, .shift]))
    }

    func testModifiersFromNSEventFlags() {
        XCTAssertEqual(Hotkey.modifiers(from: [.option, .command, .function]), [.option, .command])
        XCTAssertEqual(Hotkey.modifiers(from: []), [])
    }
}
