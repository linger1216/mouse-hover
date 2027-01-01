import AppKit

final class StatusItemController: NSObject, NSMenuDelegate {
    private let store: SettingsStore
    private let monitor: HoverMonitor
    private var statusItem: NSStatusItem?
    private var statusInfoItem: NSMenuItem?
    private var enabledItem: NSMenuItem?
    private var pause5Item: NSMenuItem?
    private var pause30Item: NSMenuItem?
    private var pauseCustomItem: NSMenuItem?
    private var resumeItem: NSMenuItem?
    private var updateItem: NSMenuItem?
    private var activateWindowItem: NSMenuItem?
    private var delayRootItem: NSMenuItem?
    private var delayMenuItems: [(delay: Int, item: NSMenuItem)] = []
    private var customDelayItem: NSMenuItem?
    private var permissionItem: NSMenuItem?
    private var tapStatusItem: NSMenuItem?
    private var diagnosticsItem: NSMenuItem?
    private var settingsItem: NSMenuItem?
    private var quitItem: NSMenuItem?
    private var settingsWindow: NSWindow?
    private var settingsController: SettingsViewController?
    private var updateObserver: NSObjectProtocol?
    private var fireObserver: NSObjectProtocol?
    private var flashWork: DispatchWorkItem?
    private var flashGeneration = 0

    private let presetDelays = [200, 300, 500, 800]

    init(store: SettingsStore, monitor: HoverMonitor) {
        self.store = store
        self.monitor = monitor
        super.init()
    }

    deinit {
        if let observer = updateObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = fireObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func setup() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self

        let statusInfo = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusInfo.isEnabled = false
        menu.addItem(statusInfo)
        statusInfoItem = statusInfo

        let enabledItem = NSMenuItem(title: "", action: #selector(toggleEnabled), keyEquivalent: "")
        enabledItem.target = self
        menu.addItem(enabledItem)
        self.enabledItem = enabledItem

        let pause5 = NSMenuItem(title: "", action: #selector(pauseFiveMinutes), keyEquivalent: "")
        pause5.target = self
        menu.addItem(pause5)
        pause5Item = pause5

        let pause30 = NSMenuItem(title: "", action: #selector(pauseThirtyMinutes), keyEquivalent: "")
        pause30.target = self
        menu.addItem(pause30)
        pause30Item = pause30

        let pauseCustom = NSMenuItem(title: "", action: #selector(pauseCustomDuration), keyEquivalent: "")
        pauseCustom.target = self
        menu.addItem(pauseCustom)
        pauseCustomItem = pauseCustom

        let resume = NSMenuItem(title: "", action: #selector(resumeMonitoring), keyEquivalent: "")
        resume.target = self
        menu.addItem(resume)
        resumeItem = resume

        menu.addItem(.separator())

        let updateItem = NSMenuItem(title: "", action: #selector(openAvailableUpdate), keyEquivalent: "")
        updateItem.target = self
        updateItem.isHidden = true
        menu.addItem(updateItem)
        self.updateItem = updateItem

        let activateWindow = NSMenuItem(title: "", action: #selector(toggleActivateWindow), keyEquivalent: "")
        activateWindow.target = self
        menu.addItem(activateWindow)
        activateWindowItem = activateWindow

        let delayRoot = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        delayRootItem = delayRoot
        let delaySubmenu = NSMenu()
        let customDelay = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        customDelay.isEnabled = false
        delaySubmenu.addItem(customDelay)
        customDelayItem = customDelay
        for delay in presetDelays {
            let delayItem = NSMenuItem(title: "\(delay) ms", action: #selector(delayPresetChosen(_:)), keyEquivalent: "")
            delayItem.target = self
            delayItem.tag = delay
            delaySubmenu.addItem(delayItem)
            delayMenuItems.append((delay, delayItem))
        }
        delayRoot.submenu = delaySubmenu
        menu.addItem(delayRoot)

        menu.addItem(.separator())

        let permissionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        menu.addItem(permissionItem)
        self.permissionItem = permissionItem

        let tapStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        menu.addItem(tapStatus)
        tapStatusItem = tapStatus

        let diagnostics = NSMenuItem(title: "", action: #selector(showDiagnostics), keyEquivalent: "")
        diagnostics.target = self
        menu.addItem(diagnostics)
        diagnosticsItem = diagnostics

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        self.settingsItem = settingsItem

        let quitItem = NSMenuItem(title: "", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        self.quitItem = quitItem

        item.menu = menu
        statusItem = item
        monitor.onStateChange = { [weak self] in
            DispatchQueue.main.async {
                self?.refreshMenu()
            }
        }
        updateObserver = NotificationCenter.default.addObserver(
            forName: .mouseHoverUpdateAvailable,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshMenu()
        }
        fireObserver = NotificationCenter.default.addObserver(
            forName: .mouseHoverDidFire,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.flashIcon()
        }
        refreshMenu()
    }

    private func refreshMenu() {
        let lang = store.language
        let paused = monitor.isPaused
        let trusted = PermissionService.isTrusted
        let tapRunning = monitor.isEventTapRunning

        let triggerText = store.triggerModifiers.isEmpty
            ? lang.text("无触发键", "No trigger key")
            : store.triggerModifiers.displayLabel
        let appText = store.effectiveAllApps
            ? lang.text("全部 App", "All apps")
            : lang.text("\(store.effectiveBundleIDs.count) 个 App", "\(store.effectiveBundleIDs.count) apps")
        let summary = "\(triggerText) · \(store.hoverDelayMs) ms · \(appText)"

        let statusText: String
        if !store.enabled {
            statusText = lang.text("已停用", "Disabled")
        } else if paused {
            statusText = lang.text("已暂停", "Paused")
        } else if !trusted {
            statusText = lang.text("缺少辅助功能权限", "Accessibility permission missing")
        } else if !tapRunning {
            statusText = lang.text("事件监听未运行", "Event tap not running")
        } else if !store.effectiveAllApps && store.effectiveBundleIDs.isEmpty {
            statusText = lang.text("未选择生效 App", "No effective apps")
        } else {
            statusText = summary
        }
        statusInfoItem?.title = statusText
        enabledItem?.title = lang.text("启用 MouseHover", "Enable MouseHover")
        enabledItem?.state = store.enabled ? .on : .off

        pause5Item?.title = lang.text("暂停 5 分钟", "Pause 5 minutes")
        pause30Item?.title = lang.text("暂停 30 分钟", "Pause 30 minutes")
        pauseCustomItem?.title = lang.text("自定义暂停…", "Pause for…")
        resumeItem?.title = lang.text("恢复监听", "Resume")
        // 已停用时隐藏暂停/恢复项，避免出现无意义的暂停选项
        pause5Item?.isHidden = !store.enabled || paused
        pause30Item?.isHidden = !store.enabled || paused
        pauseCustomItem?.isHidden = !store.enabled || paused
        resumeItem?.isHidden = !store.enabled || !paused

        if let release = UpdateService.shared.cachedRelease,
           UpdateVersion.isNewer(release.version, than: UpdateService.shared.currentVersion)
        {
            updateItem?.title = lang.text(
                "发现新版本 \(release.version)（点击更新）",
                "Update \(release.version) available (click to update)"
            )
            updateItem?.isHidden = false
        } else {
            updateItem?.isHidden = true
        }

        activateWindowItem?.title = lang.text("悬停激活未激活窗口", "Activate inactive window on hover")
        activateWindowItem?.state = store.activateInactiveWindow ? .on : .off

        delayRootItem?.title = lang.text("悬停时间", "Hover Delay")
        for (delay, delayItem) in delayMenuItems {
            delayItem.state = store.hoverDelayMs == delay ? .on : .off
        }
        let isCustomDelay = !presetDelays.contains(store.hoverDelayMs)
        customDelayItem?.title = lang.text("当前：\(store.hoverDelayMs) ms", "Current: \(store.hoverDelayMs) ms")
        customDelayItem?.state = isCustomDelay ? .on : .off
        customDelayItem?.isHidden = !isCustomDelay

        if trusted {
            permissionItem?.title = lang.text("辅助功能权限：已授予", "Accessibility permission: granted")
            permissionItem?.action = nil
            permissionItem?.target = nil
            permissionItem?.isEnabled = false
        } else {
            permissionItem?.title = lang.text(
                "⚠️ 需要辅助功能权限（点击前往系统设置）",
                "⚠️ Accessibility permission required (click to open settings)"
            )
            permissionItem?.action = #selector(openAccessibilitySettings)
            permissionItem?.target = self
            permissionItem?.isEnabled = true
        }

        if !trusted {
            tapStatusItem?.title = lang.text("事件监听：未启动（缺少权限）", "Event tap: not started (missing permission)")
            tapStatusItem?.action = nil
            tapStatusItem?.target = nil
            tapStatusItem?.isEnabled = false
        } else if tapRunning {
            tapStatusItem?.title = lang.text("事件监听：运行中", "Event tap: running")
            tapStatusItem?.action = nil
            tapStatusItem?.target = nil
            tapStatusItem?.isEnabled = false
        } else {
            tapStatusItem?.title = lang.text("事件监听：未运行（点击重试）", "Event tap: not running (click to retry)")
            tapStatusItem?.action = #selector(retryEventTap)
            tapStatusItem?.target = self
            tapStatusItem?.isEnabled = true
        }

        diagnosticsItem?.title = lang.text("诊断信息…", "Diagnostics…")
        settingsItem?.title = lang.text("设置…", "Settings…")
        quitItem?.title = lang.text("退出 MouseHover", "Quit MouseHover")

        updateStatusIcon(statusText: statusText, paused: paused, trusted: trusted, tapRunning: tapRunning)
    }

    private func updateStatusIcon(statusText: String, paused: Bool, trusted: Bool, tapRunning: Bool) {
        guard let button = statusItem?.button else { return }
        let symbolName: String
        if !store.enabled || paused {
            symbolName = "pause.circle"
        } else if !trusted || !tapRunning {
            symbolName = "exclamationmark.triangle"
        } else if !store.effectiveAllApps && store.effectiveBundleIDs.isEmpty {
            symbolName = "exclamationmark.circle"
        } else {
            symbolName = store.menuBarIcon.symbolName
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: statusText)
            ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: statusText)
        image?.isTemplate = true
        if let image {
            button.image = image
            button.title = ""
        } else {
            button.image = nil
            button.title = "MH"
        }
        button.toolTip = "MouseHover — \(statusText)"
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        monitor.ensureEventTapRunning()
        refreshMenu()
    }

    // MARK: - Actions

    @objc private func toggleEnabled() {
        store.enabled.toggle()
        refreshMenu()
    }

    @objc private func pauseFiveMinutes() {
        monitor.pause(for: 5 * 60)
        refreshMenu()
    }

    @objc private func pauseThirtyMinutes() {
        monitor.pause(for: 30 * 60)
        refreshMenu()
    }

    @objc private func pauseCustomDuration() {
        let lang = store.language
        let alert = NSAlert()
        alert.messageText = lang.text("暂停 MouseHover", "Pause MouseHover")
        alert.informativeText = lang.text("输入暂停分钟数（1–1440）：", "Pause duration in minutes (1–1440):")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 160, height: 24))
        field.stringValue = "10"
        alert.accessoryView = field
        alert.addButton(withTitle: lang.text("确定", "OK"))
        alert.addButton(withTitle: lang.text("取消", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let minutes = min(max(Int(field.stringValue.trimmingCharacters(in: .whitespaces)) ?? 10, 1), 1440)
        monitor.pause(for: TimeInterval(minutes * 60))
        refreshMenu()
    }

    @objc private func showDiagnostics() {
        let lang = store.language
        let d = monitor.diagnostics
        let trusted = PermissionService.isTrusted
        let version = UpdateService.shared.currentVersion
        let lines: [String] = [
            lang.text("版本：\(version)", "Version: \(version)"),
            lang.text(
                "辅助功能权限：\(trusted ? "已授予" : "未授予")",
                "Accessibility permission: \(trusted ? "granted" : "not granted")"
            ),
            lang.text(
                "事件监听：\(d.isEventTapRunning ? "运行中" : "未运行")",
                "Event tap: \(d.isEventTapRunning ? "running" : "not running")"
            ),
            lang.text(
                "暂停状态：\(d.isPaused ? "已暂停" : "未暂停")",
                "Paused: \(d.isPaused ? "yes" : "no")"
            ),
            lang.text(
                "事件监听被系统禁用次数：\(d.tapDisabledCount)",
                "Event tap disabled by system: \(d.tapDisabledCount)"
            ),
            lang.text("最近一次界面解析：\(d.lastResolveSummary)", "Last AX resolve: \(d.lastResolveSummary)"),
            lang.text("最近一次动作：\(d.lastFireSummary)", "Last action: \(d.lastFireSummary)"),
            lang.text(
                "最近错误：\(d.lastError ?? "无")",
                "Last error: \(d.lastError ?? "none")"
            ),
            lang.text(
                "触发方式：\(store.triggerMode.displayName(lang)) · 安全模式：\(store.safeMode ? "开" : "关")",
                "Trigger mode: \(store.triggerMode.displayName(lang)) · Safe mode: \(store.safeMode ? "on" : "off")"
            )
        ]
        let alert = NSAlert()
        alert.messageText = lang.text("MouseHover 诊断信息", "MouseHover Diagnostics")
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: lang.text("好的", "OK"))
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func flashIcon() {
        guard let button = statusItem?.button else { return }
        flashGeneration += 1
        let generation = flashGeneration
        flashWork?.cancel()
        if let image = NSImage(systemSymbolName: "cursorarrow.click.2", accessibilityDescription: "MouseHover") {
            image.isTemplate = true
            button.image = image
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.flashGeneration == generation else { return }
            self.flashWork = nil
            self.refreshMenu()
        }
        flashWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    @objc private func resumeMonitoring() {
        monitor.resume()
        refreshMenu()
    }

    @objc private func toggleActivateWindow() {
        store.activateInactiveWindow.toggle()
        refreshMenu()
    }

    @objc private func delayPresetChosen(_ sender: NSMenuItem) {
        store.hoverDelayMs = sender.tag
        refreshMenu()
    }

    @objc private func retryEventTap() {
        monitor.ensureEventTapRunning()
        refreshMenu()
    }

    @objc private func openAccessibilitySettings() {
        PermissionService.openAccessibilitySettings()
    }

    @objc private func openAvailableUpdate() {
        presentSettings(selectConfigTab: true)
    }

    @objc private func showSettings() {
        presentSettings(selectConfigTab: false)
    }

    private func presentSettings(selectConfigTab: Bool) {
        monitor.ensureEventTapRunning()
        if settingsWindow == nil {
            let controller = SettingsViewController(store: store) { [weak self] in
                self?.monitor.ensureEventTapRunning()
            }
            settingsController = controller
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 700),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = store.language.text("MouseHover 设置", "MouseHover Settings")
            window.contentViewController = controller
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        if selectConfigTab {
            settingsController?.selectConfigurationTab()
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
