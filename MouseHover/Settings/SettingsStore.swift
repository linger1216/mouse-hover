import Foundation

/// 配置存储：UserDefaults 持久化，修改立即生效并通知监听者。
final class SettingsStore {
    static let minHoverDelayMs = 100
    static let maxHoverDelayMs = 2000
    static let defaultHoverDelayMs = 300
    static let minAutoRepeatIntervalMs = 200
    static let maxAutoRepeatIntervalMs = 5000
    static let defaultAutoRepeatIntervalMs = 1000

    private enum Key {
        static let enabled = "enabled"
        static let triggerModifiers = "triggerModifiers"
        static let strictTriggerModifiers = "strictTriggerModifiers"
        static let hoverDelayMs = "hoverDelayMs"
        static let fileHoverDelayMs = "fileHoverDelayMs"
        static let folderHoverDelayMs = "folderHoverDelayMs"
        static let otherHoverDelayMs = "otherHoverDelayMs"
        static let safeMode = "safeMode"
        static let feedbackEnabled = "feedbackEnabled"
        static let menuBarIcon = "menuBarIcon"
        static let triggerMode = "triggerMode"
        static let hotkeyKeyCode = "hotkeyKeyCode"
        static let hotkeyModifiers = "hotkeyModifiers"
        static let autoRepeatIntervalMs = "autoRepeatIntervalMs"
        static let legacyOpenTarget = "openTarget"
        static let openFiles = "openFiles"
        static let openFolders = "openFolders"
        static let openOtherElements = "openOtherElements"
        static let activateInactiveWindow = "activateInactiveWindow"
        static let activateAnyAppWindow = "activateAnyAppWindow"
        static let continueActionAfterActivation = "continueActionAfterActivation"
        static let legacyOpenSidebarItems = "openSidebarItems"
        static let legacyOpenPathBarItems = "openPathBarItems"
        static let legacyOpenNavigationButtons = "openNavigationButtons"
        static let fileExtensions = "fileExtensions"
        static let launchAtLogin = "launchAtLogin"
        static let legacyTriggerAction = "triggerAction"
        static let fileAction = "fileAction"
        static let folderAction = "folderAction"
        static let otherAction = "otherAction"
        static let effectiveBundleIDs = "effectiveBundleIDs"
        static let effectiveAllApps = "effectiveAllApps"
        static let appActionOverrides = "appActionOverrides"
        static let legacyMonitoredApp = "monitoredApp"
        static let language = "language"
    }

    private let defaults: UserDefaults
    private var isLoading = true

    var enabled: Bool {
        didSet {
            guard !isLoading, enabled != oldValue else { return }
            defaults.set(enabled, forKey: Key.enabled)
            notifyChange()
        }
    }

    var triggerModifiers: ModifierSet {
        didSet {
            guard !isLoading, triggerModifiers != oldValue else { return }
            defaults.set(NSNumber(value: triggerModifiers.rawValue), forKey: Key.triggerModifiers)
            notifyChange()
        }
    }

    var strictTriggerModifiers: Bool {
        didSet {
            guard !isLoading, strictTriggerModifiers != oldValue else { return }
            defaults.set(strictTriggerModifiers, forKey: Key.strictTriggerModifiers)
            notifyChange()
        }
    }

    var hoverDelayMs: Int {
        didSet {
            let clamped = min(max(hoverDelayMs, Self.minHoverDelayMs), Self.maxHoverDelayMs)
            if clamped != hoverDelayMs {
                hoverDelayMs = clamped
            }
            guard !isLoading, hoverDelayMs != oldValue else { return }
            defaults.set(hoverDelayMs, forKey: Key.hoverDelayMs)
            notifyChange()
        }
    }

    /// 分目标悬停延迟（毫秒），0 表示跟随全局 hoverDelayMs。
    var fileHoverDelayMs: Int {
        didSet {
            let clamped = Self.clampOptionalDelay(fileHoverDelayMs)
            if clamped != fileHoverDelayMs { fileHoverDelayMs = clamped }
            guard !isLoading, fileHoverDelayMs != oldValue else { return }
            defaults.set(fileHoverDelayMs, forKey: Key.fileHoverDelayMs)
            notifyChange()
        }
    }

    var folderHoverDelayMs: Int {
        didSet {
            let clamped = Self.clampOptionalDelay(folderHoverDelayMs)
            if clamped != folderHoverDelayMs { folderHoverDelayMs = clamped }
            guard !isLoading, folderHoverDelayMs != oldValue else { return }
            defaults.set(folderHoverDelayMs, forKey: Key.folderHoverDelayMs)
            notifyChange()
        }
    }

    var otherHoverDelayMs: Int {
        didSet {
            let clamped = Self.clampOptionalDelay(otherHoverDelayMs)
            if clamped != otherHoverDelayMs { otherHoverDelayMs = clamped }
            guard !isLoading, otherHoverDelayMs != oldValue else { return }
            defaults.set(otherHoverDelayMs, forKey: Key.otherHoverDelayMs)
            notifyChange()
        }
    }

    /// 安全模式：按钮等界面元素额外等待 300 ms，降低误触风险。
    var safeMode: Bool {
        didSet {
            guard !isLoading, safeMode != oldValue else { return }
            defaults.set(safeMode, forKey: Key.safeMode)
            notifyChange()
        }
    }

    /// 触发时播放提示音并闪烁菜单栏图标。
    var feedbackEnabled: Bool {
        didSet {
            guard !isLoading, feedbackEnabled != oldValue else { return }
            defaults.set(feedbackEnabled, forKey: Key.feedbackEnabled)
            notifyChange()
        }
    }

    var menuBarIcon: MenuBarIcon {
        didSet {
            guard !isLoading, menuBarIcon != oldValue else { return }
            defaults.set(menuBarIcon.rawValue, forKey: Key.menuBarIcon)
            notifyChange()
        }
    }

    /// 触发方式：停留 / 快速左右滑动 / 两者皆可。
    var triggerMode: HoverTriggerMode {
        didSet {
            guard !isLoading, triggerMode != oldValue else { return }
            defaults.set(triggerMode.rawValue, forKey: Key.triggerMode)
            notifyChange()
        }
    }

    var autoRepeatIntervalMs: Int {
        didSet {
            let clamped = min(max(autoRepeatIntervalMs, Self.minAutoRepeatIntervalMs), Self.maxAutoRepeatIntervalMs)
            if clamped != autoRepeatIntervalMs {
                autoRepeatIntervalMs = clamped
            }
            guard !isLoading, autoRepeatIntervalMs != oldValue else { return }
            defaults.set(autoRepeatIntervalMs, forKey: Key.autoRepeatIntervalMs)
            notifyChange()
        }
    }

    var activateInactiveWindow: Bool {
        didSet {
            guard !isLoading, activateInactiveWindow != oldValue else { return }
            defaults.set(activateInactiveWindow, forKey: Key.activateInactiveWindow)
            notifyChange()
        }
    }

    var activateAnyAppWindow: Bool {
        didSet {
            guard !isLoading, activateAnyAppWindow != oldValue else { return }
            defaults.set(activateAnyAppWindow, forKey: Key.activateAnyAppWindow)
            notifyChange()
        }
    }

    var continueActionAfterActivation: Bool {
        didSet {
            guard !isLoading, continueActionAfterActivation != oldValue else { return }
            defaults.set(continueActionAfterActivation, forKey: Key.continueActionAfterActivation)
            notifyChange()
        }
    }

    var openFiles: Bool {
        didSet {
            guard !isLoading, openFiles != oldValue else { return }
            defaults.set(openFiles, forKey: Key.openFiles)
            notifyChange()
        }
    }

    var openFolders: Bool {
        didSet {
            guard !isLoading, openFolders != oldValue else { return }
            defaults.set(openFolders, forKey: Key.openFolders)
            notifyChange()
        }
    }

    var openOtherElements: Bool {
        didSet {
            guard !isLoading, openOtherElements != oldValue else { return }
            defaults.set(openOtherElements, forKey: Key.openOtherElements)
            notifyChange()
        }
    }

    var fileExtensions: [String] {
        didSet {
            guard !isLoading, fileExtensions != oldValue else { return }
            defaults.set(fileExtensions, forKey: Key.fileExtensions)
            notifyChange()
        }
    }

    var launchAtLogin: Bool {
        didSet {
            guard !isLoading, launchAtLogin != oldValue else { return }
            defaults.set(launchAtLogin, forKey: Key.launchAtLogin)
            notifyChange()
        }
    }

    var fileAction: TriggerAction {
        didSet {
            guard !isLoading, fileAction != oldValue else { return }
            defaults.set(fileAction.rawValue, forKey: Key.fileAction)
            notifyChange()
        }
    }

    var folderAction: TriggerAction {
        didSet {
            guard !isLoading, folderAction != oldValue else { return }
            defaults.set(folderAction.rawValue, forKey: Key.folderAction)
            notifyChange()
        }
    }

    var otherAction: TriggerAction {
        didSet {
            guard !isLoading, otherAction != oldValue else { return }
            defaults.set(otherAction.rawValue, forKey: Key.otherAction)
            notifyChange()
        }
    }

    /// 是否允许所有 App 生效（仍排除 MouseHover 自身与登录窗口）。
    var effectiveAllApps: Bool {
        didSet {
            guard !isLoading, effectiveAllApps != oldValue else { return }
            defaults.set(effectiveAllApps, forKey: Key.effectiveAllApps)
            notifyChange()
        }
    }

    /// 按 App 覆盖动作规则（bundleID -> AppActionOverride.rawValue）；未记录表示跟随全局。
    var appActionOverrides: [String: String] {
        didSet {
            guard !isLoading, appActionOverrides != oldValue else { return }
            defaults.set(appActionOverrides, forKey: Key.appActionOverrides)
            notifyChange()
        }
    }

    /// 生效 App 的 bundleIdentifier 列表；仅当前台 App 命中时触发。
    var effectiveBundleIDs: [String] {
        didSet {
            guard !isLoading, effectiveBundleIDs != oldValue else { return }
            defaults.set(effectiveBundleIDs, forKey: Key.effectiveBundleIDs)
            notifyChange()
        }
    }

    var language: AppLanguage {
        didSet {
            guard !isLoading, language != oldValue else { return }
            defaults.set(language.rawValue, forKey: Key.language)
            notifyChange()
        }
    }

    var targetActions: TargetActions {
        TargetActions(file: fileAction, folder: folderAction, other: otherAction)
    }

    var openTargetOptions: OpenTargetOptions {
        OpenTargetOptions(
            openFiles: openFiles,
            openFolders: openFolders,
            openOtherElements: openOtherElements,
            activateInactiveWindow: activateInactiveWindow,
            fileExtensions: fileExtensions
        )
    }

    /// 全局启用/停用快捷键（keyCode + 修饰键）。
    var hotkeyKeyCode: Int {
        didSet {
            guard !isLoading, hotkeyKeyCode != oldValue else { return }
            defaults.set(hotkeyKeyCode, forKey: Key.hotkeyKeyCode)
            notifyChange()
        }
    }

    var hotkeyModifiers: ModifierSet {
        didSet {
            guard !isLoading, hotkeyModifiers != oldValue else { return }
            defaults.set(NSNumber(value: hotkeyModifiers.rawValue), forKey: Key.hotkeyModifiers)
            notifyChange()
        }
    }

    /// 记录快捷键时暂停全局快捷键响应（不持久化）。
    var isRecordingHotkey = false

    var hotkey: Hotkey? {
        guard hotkeyKeyCode >= 0, hotkeyKeyCode <= Int(UInt16.max) else { return nil }
        let hotkey = Hotkey(keyCode: UInt16(hotkeyKeyCode), modifiers: hotkeyModifiers)
        return hotkey.isValid ? hotkey : nil
    }

    /// 非持久化 UI 状态：开机启动注册失败原因。
    var launchAtLoginError: String?

    /// 任意配置变化后回调（主线程）。
    var onChange: (() -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let value = defaults.object(forKey: Key.enabled) as? Bool {
            enabled = value
        } else {
            enabled = true
        }

        if let number = defaults.object(forKey: Key.triggerModifiers) as? NSNumber {
            triggerModifiers = ModifierSet(rawValue: number.uint64Value).intersection(.supported)
        } else {
            triggerModifiers = [.option]
        }
        strictTriggerModifiers = defaults.bool(forKey: Key.strictTriggerModifiers)

        if let value = defaults.object(forKey: Key.hoverDelayMs) as? Int {
            hoverDelayMs = min(max(value, Self.minHoverDelayMs), Self.maxHoverDelayMs)
        } else {
            hoverDelayMs = Self.defaultHoverDelayMs
        }

        if let value = defaults.object(forKey: Key.hotkeyKeyCode) as? Int,
           value >= 0, value <= Int(UInt16.max)
        {
            hotkeyKeyCode = value
        } else {
            hotkeyKeyCode = -1
        }
        if let number = defaults.object(forKey: Key.hotkeyModifiers) as? NSNumber {
            hotkeyModifiers = ModifierSet(rawValue: number.uint64Value).intersection(.supported)
        } else {
            hotkeyModifiers = []
        }

        triggerMode = defaults.string(forKey: Key.triggerMode).flatMap(HoverTriggerMode.init) ?? .dwell

        fileHoverDelayMs = Self.clampOptionalDelay(defaults.object(forKey: Key.fileHoverDelayMs) as? Int ?? 0)
        folderHoverDelayMs = Self.clampOptionalDelay(defaults.object(forKey: Key.folderHoverDelayMs) as? Int ?? 0)
        otherHoverDelayMs = Self.clampOptionalDelay(defaults.object(forKey: Key.otherHoverDelayMs) as? Int ?? 0)
        safeMode = defaults.object(forKey: Key.safeMode) as? Bool ?? true
        feedbackEnabled = defaults.object(forKey: Key.feedbackEnabled) as? Bool ?? true
        menuBarIcon = defaults.string(forKey: Key.menuBarIcon).flatMap(MenuBarIcon.init) ?? .cursor

        if let value = defaults.object(forKey: Key.autoRepeatIntervalMs) as? Int {
            autoRepeatIntervalMs = min(
                max(value, Self.minAutoRepeatIntervalMs),
                Self.maxAutoRepeatIntervalMs
            )
        } else {
            autoRepeatIntervalMs = Self.defaultAutoRepeatIntervalMs
        }

        // 旧版三选一 openTarget 迁移：foldersOnly / filesOnly / both
        let legacyFolders: Bool
        let legacyFiles: Bool
        switch defaults.string(forKey: Key.legacyOpenTarget) {
        case "foldersOnly":
            legacyFolders = true
            legacyFiles = false
        case "filesOnly":
            legacyFolders = false
            legacyFiles = true
        default:
            legacyFolders = true
            legacyFiles = true
        }
        openFolders = defaults.object(forKey: Key.openFolders) as? Bool ?? legacyFolders
        openFiles = defaults.object(forKey: Key.openFiles) as? Bool ?? legacyFiles

        if let value = defaults.object(forKey: Key.openOtherElements) as? Bool {
            openOtherElements = value
        } else {
            let legacyFlags = [
                Key.legacyOpenSidebarItems,
                Key.legacyOpenPathBarItems,
                Key.legacyOpenNavigationButtons
            ].compactMap { defaults.object(forKey: $0) as? Bool }
            openOtherElements = legacyFlags.isEmpty ? true : legacyFlags.contains(true)
        }
        activateInactiveWindow = defaults.bool(forKey: Key.activateInactiveWindow)
        activateAnyAppWindow = defaults.bool(forKey: Key.activateAnyAppWindow)
        continueActionAfterActivation = defaults.bool(forKey: Key.continueActionAfterActivation)

        if let stored = defaults.stringArray(forKey: Key.effectiveBundleIDs) {
            effectiveBundleIDs = Self.normalizeBundleIDs(stored)
        } else if let legacy = defaults.string(forKey: Key.legacyMonitoredApp), !legacy.isEmpty {
            effectiveBundleIDs = [legacy]
        } else {
            effectiveBundleIDs = ["com.apple.finder"]
        }
        effectiveAllApps = defaults.bool(forKey: Key.effectiveAllApps)
        let storedOverrides = defaults.dictionary(forKey: Key.appActionOverrides) as? [String: String] ?? [:]
        appActionOverrides = storedOverrides.filter { AppActionOverride(rawValue: $0.value) != nil }

        fileExtensions = OpenTargetFilter.normalize(defaults.stringArray(forKey: Key.fileExtensions) ?? [])

        launchAtLogin = defaults.bool(forKey: Key.launchAtLogin)

        let legacyAction = defaults.string(forKey: Key.legacyTriggerAction).flatMap(TriggerAction.init)
        let legacyTargetActions = TargetActions.legacy(from: legacyAction)
        fileAction = defaults.string(forKey: Key.fileAction).flatMap(TriggerAction.init) ?? legacyTargetActions.file
        folderAction = defaults.string(forKey: Key.folderAction).flatMap(TriggerAction.init) ?? legacyTargetActions.folder
        otherAction = defaults.string(forKey: Key.otherAction).flatMap(TriggerAction.init) ?? legacyTargetActions.other


        if let raw = defaults.string(forKey: Key.language), let value = AppLanguage(rawValue: raw) {
            language = value
        } else {
            language = .chinese
        }

        isLoading = false
    }

    func setHotkey(_ hotkey: Hotkey?) {
        if let hotkey, hotkey.isValid {
            hotkeyKeyCode = Int(hotkey.keyCode)
            hotkeyModifiers = hotkey.modifiers
        } else {
            hotkeyKeyCode = -1
            hotkeyModifiers = []
        }
    }

    func actionOverride(for bundleID: String) -> AppActionOverride {
        guard let raw = appActionOverrides[bundleID], let value = AppActionOverride(rawValue: raw) else {
            return .inherit
        }
        return value
    }

    func setActionOverride(_ value: AppActionOverride, for bundleID: String) {
        var updated = appActionOverrides
        if value == .inherit {
            updated.removeValue(forKey: bundleID)
        } else {
            updated[bundleID] = value.rawValue
        }
        if updated != appActionOverrides {
            appActionOverrides = updated
        }
    }

    /// 某 App 是否处于生效范围（排除 MouseHover 自身与登录窗口）。
    func isAppEffective(_ bundleID: String) -> Bool {
        guard !bundleID.isEmpty else { return false }
        if bundleID == Bundle.main.bundleIdentifier || Self.excludedBundleIDs.contains(bundleID) {
            return false
        }
        return effectiveAllApps || effectiveBundleIDs.contains(bundleID)
    }

    // MARK: - 配置导入 / 导出 / 重置

    struct ExportedSettings: Codable, Equatable {
        var enabled: Bool
        var triggerModifiers: UInt64
        var strictTriggerModifiers: Bool
        var hotkeyKeyCode: Int?
        var hotkeyModifiers: UInt64?
        var triggerMode: HoverTriggerMode?
        var hoverDelayMs: Int
        var fileHoverDelayMs: Int?
        var folderHoverDelayMs: Int?
        var otherHoverDelayMs: Int?
        var safeMode: Bool?
        var feedbackEnabled: Bool?
        var menuBarIcon: MenuBarIcon?
        var autoRepeatIntervalMs: Int
        var effectiveBundleIDs: [String]
        var effectiveAllApps: Bool
        var appActionOverrides: [String: String]?
        var openFiles: Bool
        var openFolders: Bool
        var openOtherElements: Bool
        var fileAction: TriggerAction
        var folderAction: TriggerAction
        var otherAction: TriggerAction
        var fileExtensions: [String]
        var activateInactiveWindow: Bool
        var activateAnyAppWindow: Bool
        var continueActionAfterActivation: Bool
        var launchAtLogin: Bool
        var language: AppLanguage
    }

    func exportConfiguration() throws -> Data {
        let exported = ExportedSettings(
            enabled: enabled,
            triggerModifiers: triggerModifiers.rawValue,
            strictTriggerModifiers: strictTriggerModifiers,
            hotkeyKeyCode: hotkeyKeyCode,
            hotkeyModifiers: hotkeyModifiers.rawValue,
            triggerMode: triggerMode,
            hoverDelayMs: hoverDelayMs,
            fileHoverDelayMs: fileHoverDelayMs,
            folderHoverDelayMs: folderHoverDelayMs,
            otherHoverDelayMs: otherHoverDelayMs,
            safeMode: safeMode,
            feedbackEnabled: feedbackEnabled,
            menuBarIcon: menuBarIcon,
            autoRepeatIntervalMs: autoRepeatIntervalMs,
            effectiveBundleIDs: effectiveBundleIDs,
            effectiveAllApps: effectiveAllApps,
            appActionOverrides: appActionOverrides,
            openFiles: openFiles,
            openFolders: openFolders,
            openOtherElements: openOtherElements,
            fileAction: fileAction,
            folderAction: folderAction,
            otherAction: otherAction,
            fileExtensions: fileExtensions,
            activateInactiveWindow: activateInactiveWindow,
            activateAnyAppWindow: activateAnyAppWindow,
            continueActionAfterActivation: continueActionAfterActivation,
            launchAtLogin: launchAtLogin,
            language: language
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(exported)
    }

    func importConfiguration(from data: Data) throws {
        let exported = try JSONDecoder().decode(ExportedSettings.self, from: data)
        apply(exported)
    }

    func resetToDefaults() {
        apply(ExportedSettings(
            enabled: true,
            triggerModifiers: ModifierSet([.option]).rawValue,
            strictTriggerModifiers: false,
            hotkeyKeyCode: -1,
            hotkeyModifiers: 0,
            triggerMode: .dwell,
            hoverDelayMs: Self.defaultHoverDelayMs,
            fileHoverDelayMs: 0,
            folderHoverDelayMs: 0,
            otherHoverDelayMs: 0,
            safeMode: true,
            feedbackEnabled: true,
            menuBarIcon: .cursor,
            autoRepeatIntervalMs: Self.defaultAutoRepeatIntervalMs,
            effectiveBundleIDs: ["com.apple.finder"],
            effectiveAllApps: false,
            appActionOverrides: [:],
            openFiles: true,
            openFolders: true,
            openOtherElements: true,
            fileAction: .doubleClick,
            folderAction: .doubleClick,
            otherAction: .singleClick,
            fileExtensions: [],
            activateInactiveWindow: false,
            activateAnyAppWindow: false,
            continueActionAfterActivation: false,
            launchAtLogin: false,
            language: .chinese
        ))
    }

    private func apply(_ exported: ExportedSettings) {
        enabled = exported.enabled
        triggerModifiers = ModifierSet(rawValue: exported.triggerModifiers).intersection(.supported)
        strictTriggerModifiers = exported.strictTriggerModifiers
        if let code = exported.hotkeyKeyCode, code >= 0, code <= Int(UInt16.max) {
            hotkeyKeyCode = code
        } else {
            hotkeyKeyCode = -1
        }
        hotkeyModifiers = ModifierSet(rawValue: exported.hotkeyModifiers ?? 0).intersection(.supported)
        triggerMode = exported.triggerMode ?? .dwell
        hoverDelayMs = exported.hoverDelayMs
        fileHoverDelayMs = Self.clampOptionalDelay(exported.fileHoverDelayMs ?? 0)
        folderHoverDelayMs = Self.clampOptionalDelay(exported.folderHoverDelayMs ?? 0)
        otherHoverDelayMs = Self.clampOptionalDelay(exported.otherHoverDelayMs ?? 0)
        safeMode = exported.safeMode ?? true
        feedbackEnabled = exported.feedbackEnabled ?? true
        menuBarIcon = exported.menuBarIcon ?? .cursor
        autoRepeatIntervalMs = exported.autoRepeatIntervalMs
        effectiveBundleIDs = Self.normalizeBundleIDs(exported.effectiveBundleIDs)
        effectiveAllApps = exported.effectiveAllApps
        appActionOverrides = (exported.appActionOverrides ?? [:]).filter { AppActionOverride(rawValue: $0.value) != nil }
        openFiles = exported.openFiles
        openFolders = exported.openFolders
        openOtherElements = exported.openOtherElements
        fileAction = exported.fileAction
        folderAction = exported.folderAction
        otherAction = exported.otherAction
        fileExtensions = OpenTargetFilter.normalize(exported.fileExtensions)
        activateInactiveWindow = exported.activateInactiveWindow
        activateAnyAppWindow = exported.activateAnyAppWindow
        continueActionAfterActivation = exported.continueActionAfterActivation
        launchAtLogin = exported.launchAtLogin
        language = exported.language
    }

    static let excludedBundleIDs: Set<String> = ["com.apple.loginwindow", "com.mousehover.app"]

    private func notifyChange() {
        onChange?()
    }

    private static func clampOptionalDelay(_ value: Int) -> Int {
        if value == 0 { return 0 }
        return min(max(value, minHoverDelayMs), maxHoverDelayMs)
    }

    private static func normalizeBundleIDs(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            let value = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value).inserted else { continue }
            result.append(value)
        }
        return result
    }
}
