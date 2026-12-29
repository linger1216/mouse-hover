import AppKit
import os

/// 执行悬停触发后的动作：原生打开/导航，或在光标处发送合成单击、双击、右键事件。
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

    func perform(plan: HoverGesture, target: HoverTarget, at point: CGPoint) {
        switch plan {
        case .singleClick:
            postLeftClick(at: point, clickState: 1)
        case .doubleClick:
            postDoubleClick(at: point)
        case .rightClick:
            postRightClick(at: point)
        case .finderFileOpen:
            openFile(URL(fileURLWithPath: target.path))
        case .finderFolderNavigate:
            openFolder(URL(fileURLWithPath: target.path))
        }
    }

    // MARK: - 文件 / 文件夹

    private func openFile(_ url: URL) {
        if !NSWorkspace.shared.open(url) {
            Self.logger.error("打开文件失败: \(url.path, privacy: .public)")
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

    // MARK: - 合成鼠标事件

    private func postLeftClick(at point: CGPoint, clickState: Int64) {
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            Self.logger.error("无法创建 CGEventSource，单击失败")
            return
        }
        postLeftClickPair(at: point, source: source, clickState: clickState)
    }

    private func postLeftClickPair(at point: CGPoint, source: CGEventSource, clickState: Int64) {
        let events: [(CGEventType, CGMouseButton)] = [
            (.leftMouseDown, .left),
            (.leftMouseUp, .left)
        ]
        for (type, button) in events {
            guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button) else {
                continue
            }
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: clickState)
            event.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventMagic)
            event.post(tap: .cghidEventTap)
        }
    }

    private func postDoubleClick(at point: CGPoint) {
        postLeftClick(at: point, clickState: 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            self?.postLeftClick(at: point, clickState: 2)
        }
    }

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
}
