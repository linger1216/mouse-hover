import AppKit
import os

/// 执行悬停触发后的动作：双击打开（文件默认应用 / 文件夹在当前 Finder 窗口进入）或右键弹出 Finder 菜单。
final class OpenActionService {
    /// 标记本应用合成的鼠标事件，事件监听器据此忽略，避免自我触发。
    static let syntheticEventMagic: Int64 = 0x4D48_5243

    private static let logger = Logger(subsystem: "com.mousehover.app", category: "OpenAction")
    private static let folderQueue = DispatchQueue(label: "com.mousehover.folder", qos: .userInitiated)

    private enum FolderOutcome {
        case navigated
        case noWindow
        case failed(String)
    }

    func perform(action: TriggerAction, url: URL, isDirectory: Bool, at point: CGPoint) {
        switch action {
        case .doubleClick:
            open(url: url, isDirectory: isDirectory)
        case .rightClick:
            postRightClick(at: point)
        }
    }

    /// Finder 界面控件（边栏项目、路径栏项目、返回/前进按钮）：
    /// 双击动作等价于单击这些控件（触发其原生行为），右键动作弹出菜单。
    func performChrome(action: TriggerAction, at point: CGPoint) {
        switch action {
        case .doubleClick:
            postLeftClick(at: point)
        case .rightClick:
            postRightClick(at: point)
        }
    }

    /// 在鼠标当前位置发送单击事件（用于点击 Finder 的边栏/路径栏/导航按钮）。
    private func postLeftClick(at point: CGPoint) {
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            Self.logger.error("无法创建 CGEventSource，单击失败")
            return
        }
        let events: [(CGEventType, CGMouseButton)] = [
            (.leftMouseDown, .left),
            (.leftMouseUp, .left)
        ]
        for (type, button) in events {
            guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button) else {
                continue
            }
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventMagic)
            event.post(tap: .cghidEventTap)
        }
    }

    @discardableResult
    private func open(url: URL, isDirectory: Bool) -> Bool {
        if isDirectory {
            openFolder(url)
            return true
        }

        let opened = NSWorkspace.shared.open(url)
        if !opened {
            Self.logger.error("打开文件失败: \(url.path, privacy: .public)")
        }
        return opened
    }

    /// 在鼠标当前位置发送右键事件，弹出 Finder 右键菜单。
    private func postRightClick(at point: CGPoint) {
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            Self.logger.error("无法创建 CGEventSource，右键失败")
            return
        }
        let events: [(CGEventType, CGMouseButton)] = [
            (.rightMouseDown, .right),
            (.rightMouseUp, .right)
        ]
        for (type, button) in events {
            guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button) else {
                continue
            }
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventMagic)
            event.post(tap: .cghidEventTap)
        }
    }

    private func openFolder(_ url: URL) {
        Self.folderQueue.async { [weak self] in
            let outcome = Self.navigateCurrentFinderWindow(to: url)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                switch outcome {
                case .navigated:
                    break
                case .noWindow:
                    self.openFolderWithFinder(url)
                case let .failed(message):
                    Self.logger.error("在当前 Finder 窗口打开文件夹失败，回退新窗口: \(message, privacy: .public)")
                    self.openFolderWithFinder(url)
                }
            }
        }
    }

    /// 用 Finder AppleScript 把当前窗口的 target 设为该文件夹，避免新开窗口。
    private static func navigateCurrentFinderWindow(to url: URL) -> FolderOutcome {
        let escaped = escapeAppleScriptString(url.path)
        let source = """
        tell application "Finder"
            if (count of windows) is 0 then
                return "no-window"
            end if
            set target of front window to (POSIX file "\(escaped)")
            return "ok"
        end tell
        """
        guard let script = NSAppleScript(source: source) else {
            return .failed("无法创建 AppleScript")
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if let error {
            let message = (error["NSAppleScriptErrorMessage"] as? String) ?? "\(error)"
            return .failed(message)
        }
        switch result.stringValue {
        case "ok":
            return .navigated
        case "no-window":
            return .noWindow
        default:
            return .failed("未知返回: \(result.stringValue ?? "nil")")
        }
    }

    private func openFolderWithFinder(_ url: URL) {
        let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder")
            ?? URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([url], withApplicationAt: finderURL, configuration: configuration) { _, error in
            if let error {
                Self.logger.error("用 Finder 打开文件夹失败: \(url.path, privacy: .public), \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private static func escapeAppleScriptString(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }
}
