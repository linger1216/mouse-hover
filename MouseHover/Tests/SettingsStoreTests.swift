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
        XCTAssertEqual(store.autoRepeatIntervalMs, 1000)
        XCTAssertTrue(store.openFiles)
        XCTAssertTrue(store.openFolders)
        XCTAssertTrue(store.openOtherElements)
        XCTAssertFalse(store.activateInactiveWindow)
        XCTAssertEqual(store.effectiveBundleIDs, ["com.apple.finder"])
        XCTAssertEqual(store.fileExtensions, [])
        XCTAssertFalse(store.launchAtLogin)
        XCTAssertEqual(store.fileAction, .doubleClick)
        XCTAssertEqual(store.folderAction, .doubleClick)
        XCTAssertEqual(store.otherAction, .singleClick)
        XCTAssertEqual(store.effectiveBundleIDs, ["com.apple.finder"])
        XCTAssertEqual(store.language, .chinese)
        XCTAssertNil(store.launchAtLoginError)
    }

    func testPersistenceRoundTrip() {
        let store = SettingsStore(defaults: defaults)
        store.enabled = false
        store.triggerModifiers = [.command, .control]
        store.hoverDelayMs = 800
        store.autoRepeatIntervalMs = 1500
        store.openFolders = true
        store.openFiles = false
        store.openOtherElements = false
        store.activateInactiveWindow = true
        store.effectiveBundleIDs = ["com.apple.finder", "com.apple.TextEdit"]
        store.fileExtensions = ["pdf", "docx"]
        store.launchAtLogin = true
        store.fileAction = .singleClick
        store.folderAction = .doubleClick
        store.otherAction = .rightClick
        store.language = .english

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertFalse(reloaded.enabled)
        XCTAssertEqual(reloaded.triggerModifiers, [.command, .control])
        XCTAssertEqual(reloaded.hoverDelayMs, 800)
        XCTAssertEqual(reloaded.autoRepeatIntervalMs, 1500)
        XCTAssertTrue(reloaded.openFolders)
        XCTAssertFalse(reloaded.openFiles)
        XCTAssertFalse(reloaded.openOtherElements)
        XCTAssertTrue(reloaded.activateInactiveWindow)
        XCTAssertEqual(reloaded.effectiveBundleIDs, ["com.apple.finder", "com.apple.TextEdit"])
        XCTAssertEqual(reloaded.fileExtensions, ["pdf", "docx"])
        XCTAssertTrue(reloaded.launchAtLogin)
        XCTAssertEqual(reloaded.fileAction, .singleClick)
        XCTAssertEqual(reloaded.folderAction, .doubleClick)
        XCTAssertEqual(reloaded.otherAction, .rightClick)
        XCTAssertEqual(reloaded.language, .english)
    }

    func testLegacyOpenTargetMigration() {
        defaults.set("foldersOnly", forKey: "openTarget")
        var store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.openFolders)
        XCTAssertFalse(store.openFiles)
        XCTAssertTrue(store.openOtherElements)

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

    func testLegacyChromeFlagsAndMonitoredAppMigration() {
        defaults.set(true, forKey: "openSidebarItems")
        defaults.set(false, forKey: "openPathBarItems")
        defaults.set(false, forKey: "openNavigationButtons")
        defaults.set("com.apple.finder", forKey: "monitoredApp")
        let store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.openOtherElements)
        XCTAssertFalse(store.activateInactiveWindow)
        XCTAssertEqual(store.effectiveBundleIDs, ["com.apple.finder"])

        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(false, forKey: "openSidebarItems")
        defaults.set(false, forKey: "openPathBarItems")
        defaults.set(false, forKey: "openNavigationButtons")
        let second = SettingsStore(defaults: defaults)
        XCTAssertFalse(second.openOtherElements)

        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(false, forKey: "openOtherElements")
        defaults.set(true, forKey: "openSidebarItems")
        let third = SettingsStore(defaults: defaults)
        XCTAssertFalse(third.openOtherElements)
    }

    func testEffectiveBundleIDsDeduplicatedOnLoad() {
        defaults.set(["com.apple.finder", " com.apple.finder ", "", "com.apple.TextEdit"], forKey: "effectiveBundleIDs")
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.effectiveBundleIDs, ["com.apple.finder", "com.apple.TextEdit"])
    }

    func testNewConfigInvalidValuesFallbackToDefaults() {
        defaults.set("unknown-action", forKey: "fileAction")
        defaults.set("fr", forKey: "language")
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.fileAction, .doubleClick)
        XCTAssertEqual(store.folderAction, .doubleClick)
        XCTAssertEqual(store.otherAction, .singleClick)
        XCTAssertEqual(store.effectiveBundleIDs, ["com.apple.finder"])
        XCTAssertEqual(store.language, .chinese)
    }

    func testLegacyTriggerActionMigration() {
        defaults.set("doubleClick", forKey: "triggerAction")
        var store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.fileAction, .doubleClick)
        XCTAssertEqual(store.folderAction, .doubleClick)
        XCTAssertEqual(store.otherAction, .singleClick)

        defaults.removePersistentDomain(forName: suiteName)
        defaults.set("rightClick", forKey: "triggerAction")
        store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.fileAction, .rightClick)
        XCTAssertEqual(store.folderAction, .rightClick)
        XCTAssertEqual(store.otherAction, .rightClick)

        defaults.set("singleClick", forKey: "fileAction")
        store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.fileAction, .singleClick)
        XCTAssertEqual(store.folderAction, .rightClick)
        XCTAssertEqual(store.otherAction, .rightClick)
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

    func testAutoRepeatIntervalClampedToRange() {
        let store = SettingsStore(defaults: defaults)
        store.autoRepeatIntervalMs = 50
        XCTAssertEqual(store.autoRepeatIntervalMs, 200)
        store.autoRepeatIntervalMs = 9000
        XCTAssertEqual(store.autoRepeatIntervalMs, 5000)
        store.autoRepeatIntervalMs = 1200
        XCTAssertEqual(store.autoRepeatIntervalMs, 1200)

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.autoRepeatIntervalMs, 1200)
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
