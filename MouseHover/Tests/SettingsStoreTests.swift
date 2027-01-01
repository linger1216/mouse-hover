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
        XCTAssertEqual(store.triggerMode, .dwell)
        XCTAssertEqual(store.fileHoverDelayMs, 0)
        XCTAssertEqual(store.folderHoverDelayMs, 0)
        XCTAssertEqual(store.otherHoverDelayMs, 0)
        XCTAssertTrue(store.safeMode)
        XCTAssertTrue(store.feedbackEnabled)
        XCTAssertEqual(store.menuBarIcon, .cursor)
        XCTAssertTrue(store.openFiles)
        XCTAssertTrue(store.openFolders)
        XCTAssertTrue(store.openOtherElements)
        XCTAssertFalse(store.activateInactiveWindow)
        XCTAssertFalse(store.activateAnyAppWindow)
        XCTAssertFalse(store.continueActionAfterActivation)
        XCTAssertFalse(store.strictTriggerModifiers)
        XCTAssertFalse(store.effectiveAllApps)
        XCTAssertEqual(store.effectiveBundleIDs, ["com.apple.finder"])
        XCTAssertTrue(store.appActionOverrides.isEmpty)
        XCTAssertNil(store.hotkey)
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
        store.triggerMode = .flick
        store.fileHoverDelayMs = 450
        store.folderHoverDelayMs = 600
        store.otherHoverDelayMs = 700
        store.safeMode = false
        store.feedbackEnabled = false
        store.menuBarIcon = .hand
        store.openFolders = true
        store.openFiles = false
        store.openOtherElements = false
        store.activateInactiveWindow = true
        store.activateAnyAppWindow = true
        store.continueActionAfterActivation = true
        store.strictTriggerModifiers = true
        store.effectiveAllApps = true
        store.effectiveBundleIDs = ["com.apple.finder", "com.apple.TextEdit"]
        store.setActionOverride(.singleClick, for: "com.apple.TextEdit")
        store.setHotkey(Hotkey(keyCode: 4, modifiers: [.option, .command]))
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
        XCTAssertEqual(reloaded.triggerMode, .flick)
        XCTAssertEqual(reloaded.fileHoverDelayMs, 450)
        XCTAssertEqual(reloaded.folderHoverDelayMs, 600)
        XCTAssertEqual(reloaded.otherHoverDelayMs, 700)
        XCTAssertFalse(reloaded.safeMode)
        XCTAssertFalse(reloaded.feedbackEnabled)
        XCTAssertEqual(reloaded.menuBarIcon, .hand)
        XCTAssertTrue(reloaded.openFolders)
        XCTAssertFalse(reloaded.openFiles)
        XCTAssertFalse(reloaded.openOtherElements)
        XCTAssertTrue(reloaded.activateInactiveWindow)
        XCTAssertTrue(reloaded.activateAnyAppWindow)
        XCTAssertTrue(reloaded.continueActionAfterActivation)
        XCTAssertTrue(reloaded.strictTriggerModifiers)
        XCTAssertTrue(reloaded.effectiveAllApps)
        XCTAssertEqual(reloaded.effectiveBundleIDs, ["com.apple.finder", "com.apple.TextEdit"])
        XCTAssertEqual(reloaded.actionOverride(for: "com.apple.TextEdit"), .singleClick)
        XCTAssertEqual(reloaded.hotkey, Hotkey(keyCode: 4, modifiers: [.option, .command]))
        XCTAssertEqual(reloaded.actionOverride(for: "com.apple.finder"), .inherit)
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
        XCTAssertFalse(store.activateAnyAppWindow)
        XCTAssertFalse(store.continueActionAfterActivation)
        XCTAssertFalse(store.strictTriggerModifiers)
        XCTAssertFalse(store.effectiveAllApps)
        XCTAssertEqual(store.effectiveBundleIDs, ["com.apple.finder"])
        XCTAssertTrue(store.appActionOverrides.isEmpty)
        XCTAssertNil(store.hotkey)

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

    func testIsAppEffective() {
        let store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.isAppEffective("com.apple.finder"))
        XCTAssertFalse(store.isAppEffective("com.apple.TextEdit"))
        XCTAssertFalse(store.isAppEffective(""))
        XCTAssertFalse(store.isAppEffective("com.mousehover.app"))
        XCTAssertFalse(store.isAppEffective("com.apple.loginwindow"))

        store.effectiveAllApps = true
        XCTAssertTrue(store.isAppEffective("com.apple.TextEdit"))
        XCTAssertFalse(store.isAppEffective("com.mousehover.app"))
        XCTAssertFalse(store.isAppEffective("com.apple.loginwindow"))
    }

    func testExportImportAndReset() throws {
        let store = SettingsStore(defaults: defaults)
        store.enabled = false
        store.triggerModifiers = [.command, .shift]
        store.strictTriggerModifiers = true
        store.hoverDelayMs = 650
        store.autoRepeatIntervalMs = 1300
        store.effectiveBundleIDs = ["com.apple.finder", "com.apple.TextEdit"]
        store.effectiveAllApps = true
        store.setActionOverride(.rightClick, for: "com.apple.TextEdit")
        store.setHotkey(Hotkey(keyCode: 37, modifiers: [.control, .shift]))
        store.triggerMode = .both
        store.fileHoverDelayMs = 350
        store.safeMode = false
        store.feedbackEnabled = false
        store.menuBarIcon = .mouse
        store.openFiles = false
        store.openFolders = true
        store.openOtherElements = false
        store.fileAction = .rightClick
        store.folderAction = .singleClick
        store.otherAction = .doubleClick
        store.fileExtensions = ["pdf", "docx"]
        store.activateInactiveWindow = true
        store.activateAnyAppWindow = true
        store.continueActionAfterActivation = true
        store.launchAtLogin = true
        store.language = .english

        let data = try store.exportConfiguration()
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertTrue(json?["fileAction"] != nil)

        let imported = SettingsStore(defaults: UserDefaults(suiteName: "MouseHoverImport.\(UUID().uuidString)")!)
        try imported.importConfiguration(from: data)
        XCTAssertFalse(imported.enabled)
        XCTAssertEqual(imported.triggerModifiers, [.command, .shift])
        XCTAssertTrue(imported.strictTriggerModifiers)
        XCTAssertEqual(imported.hoverDelayMs, 650)
        XCTAssertEqual(imported.autoRepeatIntervalMs, 1300)
        XCTAssertEqual(imported.effectiveBundleIDs, ["com.apple.finder", "com.apple.TextEdit"])
        XCTAssertTrue(imported.effectiveAllApps)
        XCTAssertEqual(imported.actionOverride(for: "com.apple.TextEdit"), .rightClick)
        XCTAssertEqual(imported.hotkey, Hotkey(keyCode: 37, modifiers: [.control, .shift]))
        XCTAssertEqual(imported.triggerMode, .both)
        XCTAssertEqual(imported.fileHoverDelayMs, 350)
        XCTAssertFalse(imported.safeMode)
        XCTAssertFalse(imported.feedbackEnabled)
        XCTAssertEqual(imported.menuBarIcon, .mouse)
        XCTAssertFalse(imported.openFiles)
        XCTAssertTrue(imported.openFolders)
        XCTAssertFalse(imported.openOtherElements)
        XCTAssertEqual(imported.fileAction, .rightClick)
        XCTAssertEqual(imported.folderAction, .singleClick)
        XCTAssertEqual(imported.otherAction, .doubleClick)
        XCTAssertEqual(imported.fileExtensions, ["pdf", "docx"])
        XCTAssertTrue(imported.activateInactiveWindow)
        XCTAssertTrue(imported.activateAnyAppWindow)
        XCTAssertTrue(imported.continueActionAfterActivation)
        XCTAssertTrue(imported.launchAtLogin)
        XCTAssertEqual(imported.language, .english)

        imported.resetToDefaults()
        XCTAssertTrue(imported.enabled)
        XCTAssertEqual(imported.triggerModifiers, [.option])
        XCTAssertFalse(imported.strictTriggerModifiers)
        XCTAssertEqual(imported.hoverDelayMs, 300)
        XCTAssertEqual(imported.autoRepeatIntervalMs, 1000)
        XCTAssertEqual(imported.triggerMode, .dwell)
        XCTAssertEqual(imported.fileHoverDelayMs, 0)
        XCTAssertTrue(imported.safeMode)
        XCTAssertTrue(imported.feedbackEnabled)
        XCTAssertEqual(imported.menuBarIcon, .cursor)
        XCTAssertEqual(imported.effectiveBundleIDs, ["com.apple.finder"])
        XCTAssertFalse(imported.effectiveAllApps)
        XCTAssertTrue(imported.appActionOverrides.isEmpty)
        XCTAssertNil(imported.hotkey)
        XCTAssertTrue(imported.openFiles)
        XCTAssertTrue(imported.openFolders)
        XCTAssertTrue(imported.openOtherElements)
        XCTAssertEqual(imported.fileAction, .doubleClick)
        XCTAssertEqual(imported.folderAction, .doubleClick)
        XCTAssertEqual(imported.otherAction, .singleClick)
        XCTAssertEqual(imported.fileExtensions, [])
        XCTAssertFalse(imported.activateInactiveWindow)
        XCTAssertEqual(imported.language, .chinese)

        var threw = false
        do {
            try imported.importConfiguration(from: Data("not json".utf8))
        } catch {
            threw = true
        }
        XCTAssertTrue(threw)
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

    func testOptionalPerTargetDelayClamped() {
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.fileHoverDelayMs, 0)
        store.fileHoverDelayMs = 50
        XCTAssertEqual(store.fileHoverDelayMs, 100)
        store.folderHoverDelayMs = 5000
        XCTAssertEqual(store.folderHoverDelayMs, 2000)
        store.otherHoverDelayMs = 0
        XCTAssertEqual(store.otherHoverDelayMs, 0)
        store.otherHoverDelayMs = 650
        XCTAssertEqual(store.otherHoverDelayMs, 650)

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.fileHoverDelayMs, 100)
        XCTAssertEqual(reloaded.folderHoverDelayMs, 2000)
        XCTAssertEqual(reloaded.otherHoverDelayMs, 650)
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
