import AppKit
import os

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.mousehover.app", category: "App")
    private var store: SettingsStore!
    private var monitor: HoverMonitor!
    private var statusController: StatusItemController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        store = SettingsStore()
        if Bundle.main.bundleIdentifier != nil {
            store.launchAtLogin = LaunchAtLoginService.isEnabled
        }

        monitor = HoverMonitor(store: store)
        statusController = StatusItemController(store: store, monitor: monitor)
        statusController.setup()
        monitor.start()

        let trusted = PermissionService.isTrusted
        logger.notice("应用启动，辅助功能权限: \(trusted ? "已授予" : "未授予", privacy: .public)")
        if !trusted {
            PermissionService.promptIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
    }
}
