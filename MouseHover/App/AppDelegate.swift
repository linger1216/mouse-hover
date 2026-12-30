import AppKit
import os

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.mousehover.app", category: "App")
    private var store: SettingsStore!
    private var monitor: HoverMonitor!
    private var statusController: StatusItemController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        // 单实例保护：已有实例时激活旧实例并退出，避免重复触发。
        if let bundleID = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if let existing = others.first {
                existing.activate(options: [.activateAllWindows])
                NSApp.terminate(nil)
                return
            }
        }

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
        UpdateService.shared.autoCheckForUpdate()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
    }
}
