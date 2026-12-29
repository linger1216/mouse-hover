import XCTest
@testable import MouseHover

final class SettingsStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "MouseHoverTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testDefaults() {
        let store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.enabled)
        XCTAssertEqual(store.triggerModifiers, [.option])
        XCTAssertEqual(store.hoverDelayMs, 300)
        XCTAssertTrue(store.openFiles)
        XCTAssertTrue(store.openFolders)
        XCTAssertFalse(store.openSidebarItems)
        XCTAssertFalse(store.openPathBarItems)
        XCTAssertFalse(store.openNavigationButtons)
        XCTAssertEqual(store.fileExtensions, [])
        XCTAssertFalse(store.launchAtLogin)
        XCTAssertEqual(store.triggerAction, .doubleClick)
        XCTAssertEqual(store.monitoredApp, .finder)
        XCTAssertEqual(store.language, .chinese)
        XCTAssertNil(store.launchAtLoginError)
    }

    func testPersistenceRoundTrip() {
        let store = SettingsStore(defaults: defaults)
        store.enabled = false
        store.triggerModifiers = [.command, .control]
        store.hoverDelayMs = 800
        store.openFolders = true
        store.openFiles = false
        store.openSidebarItems = true
        store.openPathBarItems = true
        store.openNavigationButtons = true
        store.fileExtensions = ["pdf", "docx"]
        store.launchAtLogin = true
        store.triggerAction = .rightClick
        store.language = .english

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertFalse(reloaded.enabled)
        XCTAssertEqual(reloaded.triggerModifiers, [.command, .control])
        XCTAssertEqual(reloaded.hoverDelayMs, 800)
        XCTAssertTrue(reloaded.openFolders)
        XCTAssertFalse(reloaded.openFiles)
        XCTAssertTrue(reloaded.openSidebarItems)
        XCTAssertTrue(reloaded.openPathBarItems)
        XCTAssertTrue(reloaded.openNavigationButtons)
        XCTAssertEqual(reloaded.fileExtensions, ["pdf", "docx"])
        XCTAssertTrue(reloaded.launchAtLogin)
        XCTAssertEqual(reloaded.triggerAction, .rightClick)
        XCTAssertEqual(reloaded.monitoredApp, .finder)
        XCTAssertEqual(reloaded.language, .english)
    }

    func testLegacyOpenTargetMigration() {
        defaults.set("foldersOnly", forKey: "openTarget")
        var store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.openFolders)
        XCTAssertFalse(store.openFiles)
        XCTAssertFalse(store.openSidebarItems)

        defaults.removePersistentDomain(forName: suiteName)
        defaults.set("filesOnly", forKey: "openTarget")
        store = SettingsStore(defaults: defaults)
        XCTAssertFalse(store.openFolders)
        XCTAssertTrue(store.openFiles)

        defaults.removePersistentDomain(forName: suiteName)
        defaults.set("both", forKey: "openTarget")
        store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.openFolders)
        XCTAssertTrue(store.openFiles)

        // 新键存在时优先生效
        defaults.set(false, forKey: "openFolders")
        store = SettingsStore(defaults: defaults)
        XCTAssertFalse(store.openFolders)
        XCTAssertTrue(store.openFiles)
    }

    func testNewConfigInvalidValuesFallbackToDefaults() {
        defaults.set("unknown-action", forKey: "triggerAction")
        defaults.set("com.example.other", forKey: "monitoredApp")
        defaults.set("fr", forKey: "language")
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.triggerAction, .doubleClick)
        XCTAssertEqual(store.monitoredApp, .finder)
        XCTAssertEqual(store.language, .chinese)
    }

    func testEmptyTriggerModifiersPersisted() {
        let store = SettingsStore(defaults: defaults)
        store.triggerModifiers = []
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.triggerModifiers, [])
    }

    func testHoverDelayClampedToRange() {
        let store = SettingsStore(defaults: defaults)
        store.hoverDelayMs = 50
        XCTAssertEqual(store.hoverDelayMs, 100)
        store.hoverDelayMs = 5000
        XCTAssertEqual(store.hoverDelayMs, 2000)
        store.hoverDelayMs = 150
        XCTAssertEqual(store.hoverDelayMs, 150)

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.hoverDelayMs, 150)
    }

    func testExtensionsNormalizedOnLoadAndSave() {
        defaults.set([" .PDF ", "pdf", "", "docx"], forKey: "fileExtensions")
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.fileExtensions, ["pdf", "docx"])

        store.fileExtensions = OpenTargetFilter.parseExtensions(from: "PNG, .JPG")
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.fileExtensions, ["png", "jpg"])
    }

    func testChangeCallbackFiresAndInitDoesNot() {
        var count = 0
        let store = SettingsStore(defaults: defaults)
        store.onChange = { count += 1 }
        store.hoverDelayMs = 500
        store.openFiles = false
        XCTAssertEqual(count, 2)
        store.hoverDelayMs = 500 // 未变化不通知
        XCTAssertEqual(count, 2)
    }
}
