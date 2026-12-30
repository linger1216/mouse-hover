import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import os

/// 在光标处发送合成单击、双击或右键鼠标事件。
final class OpenActionService: HoverActionPerforming {
    /// 标记本应用合成的鼠标事件，事件监听器据此忽略，避免自我触发。
    static let syntheticEventMagic: Int64 = 0x4D48_5243

    private static let logger = Logger(subsystem: "com.mousehover.app", category: "OpenAction")

    func perform(plan: HoverGesture, at point: CGPoint) {
        switch plan {
        case .singleClick:
            postLeftClick(at: point, clickState: 1)
        case .doubleClick:
            postDoubleClick(at: point)
        case .rightClick:
            postRightClick(at: point)
        case .activateWindow:
            activateWindow(at: point)
        }
    }

    // MARK: - 激活未激活窗口

    /// 将光标下的未激活窗口带到前台（不发送点击）。
    private func activateWindow(at point: CGPoint) {
        let systemWide = AXUIElementCreateSystemWide()
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &element) == .success,
              let start = element
        else { return }

        let window = windowElement(from: start)
        var pid: pid_t = 0
        if let window {
            AXUIElementGetPid(window, &pid)
        } else {
            AXUIElementGetPid(start, &pid)
        }
        if let window {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        if pid > 0, let app = NSRunningApplication(processIdentifier: pid) {
            app.activate(options: [.activateAllWindows])
            if let window {
                // 激活后再确保目标窗口位于最前
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    AXUIElementPerformAction(window, kAXRaiseAction as CFString)
                }
            }
        }
    }

    private func windowElement(from start: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = start
        for _ in 0..<14 {
            guard let element = current else { return nil }
            var role: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
               (role as? String) == kAXWindowRole
            {
                return element
            }
            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parent) == .success,
                  let parent,
                  CFGetTypeID(parent) == AXUIElementGetTypeID()
            else { return nil }
            current = (parent as! AXUIElement)
        }
        return nil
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
