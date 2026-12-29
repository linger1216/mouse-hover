import AppKit

final class StatusItemController: NSObject, NSMenuDelegate {
    private let store: SettingsStore
    private let monitor: HoverMonitor
    private var statusItem: NSStatusItem?
    private var enabledItem: NSMenuItem?
    private var permissionItem: NSMenuItem?
    private var settingsItem: NSMenuItem?
    private var quitItem: NSMenuItem?
    private var settingsWindow: NSWindow?

    init(store: SettingsStore, monitor: HoverMonitor) {
        self.store = store
        self.monitor = monitor
        super.init()
    }

    func setup() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "cursorarrow.motionlines", accessibilityDescription: "MouseHover")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "MouseHover"
        }

        let menu = NSMenu()
        menu.delegate = self

        let enabledItem = NSMenuItem(title: "已启用", action: #selector(toggleEnabled), keyEquivalent: "")
        enabledItem.target = self
        menu.addItem(enabledItem)
        self.enabledItem = enabledItem

        menu.addItem(.separator())

        let permissionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        menu.addItem(permissionItem)
        self.permissionItem = permissionItem

        let settingsItem = NSMenuItem(title: "", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        self.settingsItem = settingsItem

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        self.quitItem = quitItem

        item.menu = menu
        statusItem = item
        refreshMenu()
    }

    private func refreshMenu() {
        let lang = store.language
        enabledItem?.title = store.enabled
            ? lang.text("已启用", "Enabled")
            : lang.text("已停用", "Disabled")
        enabledItem?.state = store.enabled ? .on : .off

        if PermissionService.isTrusted {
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
        settingsItem?.title = lang.text("设置…", "Settings…")
        quitItem?.title = lang.text("退出 MouseHover", "Quit MouseHover")
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        refreshMenu()
        monitor.ensureEventTapRunning()
    }

    // MARK: - Actions

    @objc private func toggleEnabled() {
        store.enabled.toggle()
        refreshMenu()
    }

    @objc private func openAccessibilitySettings() {
        PermissionService.openAccessibilitySettings()
    }

    @objc private func showSettings() {
        monitor.ensureEventTapRunning()
        if settingsWindow == nil {
            let controller = SettingsViewController(store: store) { [weak self] in
                self?.monitor.ensureEventTapRunning()
            }
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 600, height: 700),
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
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
