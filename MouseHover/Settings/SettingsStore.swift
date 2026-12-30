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
        static let hoverDelayMs = "hoverDelayMs"
        static let autoRepeatIntervalMs = "autoRepeatIntervalMs"
        static let legacyOpenTarget = "openTarget"
        static let openFiles = "openFiles"
        static let openFolders = "openFolders"
        static let openOtherElements = "openOtherElements"
        static let activateInactiveWindow = "activateInactiveWindow"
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

        if let value = defaults.object(forKey: Key.hoverDelayMs) as? Int {
            hoverDelayMs = min(max(value, Self.minHoverDelayMs), Self.maxHoverDelayMs)
        } else {
            hoverDelayMs = Self.defaultHoverDelayMs
        }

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

        if let stored = defaults.stringArray(forKey: Key.effectiveBundleIDs) {
            effectiveBundleIDs = Self.normalizeBundleIDs(stored)
        } else if let legacy = defaults.string(forKey: Key.legacyMonitoredApp), !legacy.isEmpty {
            effectiveBundleIDs = [legacy]
        } else {
            effectiveBundleIDs = ["com.apple.finder"]
        }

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

    private func notifyChange() {
        onChange?()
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
