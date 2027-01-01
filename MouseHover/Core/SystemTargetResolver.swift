import AppKit
import ApplicationServices
import Foundation

protocol HoverTargetResolving {
    func resolveHover(at point: CGPoint) -> HoverResolution
}

struct HoverResolution {
    let target: HoverTarget?
    let bundleID: String?
    let isInactiveWindow: Bool
    /// 目标控件在屏幕坐标中的范围（用于滑动触发校验是否在同一目标内）。
    var frame: CGRect? = nil
}

/// 通用目标解析：通过系统级 AX 命中光标下的元素，分类为文件、文件夹、其他界面元素或未激活窗口。
final class SystemTargetResolver: HoverTargetResolving {
    private static let maxDepth = 16
    private static let finderBundleID = "com.apple.finder"
    private static let ignoredPathPrefixes = [
        "/System/Library/CoreServices/Finder.app/"
    ]
    private static let itemRoles: Set<String> = [
        "AXImage", "AXTextField", "AXStaticText", "AXCell", "AXRow",
        "AXLink", "AXGroup", "AXButton"
    ]
    private static let sidebarOutlineDescriptions = ["边栏", "sidebar"]
    private static let pathBarDescriptions = ["路径", "path"]
    private static let navigationLabels: Set<String> = ["返回", "前进", "back", "forward"]
    private static let preferredIdentityRoles = [
        "AXButton", "AXLink", "AXRow", "AXCell", "AXTextField", "AXStaticText", "AXImage"
    ]

    func resolveHover(at point: CGPoint) -> HoverResolution {
        let systemWide = AXUIElementCreateSystemWide()
        var element: AXUIElement?
        let status = AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &element)
        guard status == .success, let start = element else {
            return HoverResolution(target: nil, bundleID: nil, isInactiveWindow: false)
        }

        var chain: [AXUIElement] = []
        var current: AXUIElement? = start
        while let element = current, chain.count < Self.maxDepth {
            chain.append(element)
            let role = stringAttribute(element, kAXRoleAttribute) ?? ""
            if role == kAXWindowRole || role == kAXApplicationRole { break }
            current = parent(of: element)
        }

        let window = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXWindowRole })
        var pid: pid_t = 0
        if let window {
            AXUIElementGetPid(window, &pid)
        }
        if pid == 0 {
            AXUIElementGetPid(start, &pid)
        }
        let bundleID = pid > 0
            ? NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
            : nil

        // 未激活窗口：光标所在窗口不属于当前前台 App，或同一 App 的非主窗口。
        if !isWindowActive(window: window, pid: pid) {
            guard let window else {
                return HoverResolution(target: nil, bundleID: bundleID, isInactiveWindow: true)
            }
            let identity = windowIdentity(window: window, bundleID: bundleID)
            let target = HoverTarget(
                path: "",
                isDirectory: false,
                kind: .inactiveWindow,
                identifier: identity
            )
            return HoverResolution(
                target: target,
                bundleID: bundleID,
                isInactiveWindow: true,
                frame: frameAttribute(window)
            )
        }

        let windowFrame = window.flatMap(frameAttribute) ?? chain.last.flatMap(frameAttribute)
        let isFinder = bundleID == Self.finderBundleID
        if let classified = classify(chain: chain, point: point, isFinder: isFinder, windowFrame: windowFrame) {
            return HoverResolution(
                target: classified.target,
                bundleID: bundleID,
                isInactiveWindow: false,
                frame: classified.frame
            )
        }
        return HoverResolution(target: nil, bundleID: bundleID, isInactiveWindow: false)
    }

    /// 兼容入口：忽略窗口激活状态，按前台 App 上下文返回目标。
    func resolve(at point: CGPoint, frontmostBundleID: String? = nil) -> HoverTarget? {
        let resolution = resolveHover(at: point)
        return resolution.isInactiveWindow ? nil : resolution.target
    }

    private struct ClassifiedTarget {
        let target: HoverTarget
        let frame: CGRect?
    }

    private func classify(chain: [AXUIElement], point: CGPoint, isFinder: Bool, windowFrame: CGRect?) -> ClassifiedTarget? {
        // Finder 工具栏/路径栏/边栏统一归为“其他界面元素”，由动作层执行单击/右键。
        if isFinder, isFinderChrome(chain) {
            return resolveFinderChromeTarget(chain: chain, point: point)
        }

        if let classified = resolveFileSystemTarget(chain: chain, point: point, windowFrame: windowFrame, isFinder: isFinder) {
            return classified
        }

        return makeOtherTarget(chain: chain, point: point)
    }

    private func isWindowActive(window: AXUIElement?, pid: pid_t) -> Bool {
        guard pid > 0, let front = NSWorkspace.shared.frontmostApplication else { return false }
        guard front.processIdentifier == pid else { return false }
        guard let window else { return true }
        if let focused = focusedWindow(pid: pid) {
            return CFEqual(window, focused)
        }
        let main = boolAttribute(window, kAXMainAttribute)
        let focusedAttr = boolAttribute(window, kAXFocusedAttribute)
        if main == nil && focusedAttr == nil { return true }
        return (main ?? false) || (focusedAttr ?? false)
    }

    private func focusedWindow(pid: pid_t) -> AXUIElement? {
        let appElement = AXUIElementCreateApplication(pid)
        if let focused = elementAttribute(appElement, kAXFocusedWindowAttribute) {
            return focused
        }
        return elementAttribute(appElement, kAXMainWindowAttribute)
    }

    private func elementAttribute(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    private func windowIdentity(window: AXUIElement, bundleID: String?) -> String {
        let title = stringAttribute(window, kAXTitleAttribute) ?? ""
        let rect = frameAttribute(window)
        let suffix = rect.map { "\(Int($0.midX)),\(Int($0.midY))" } ?? "?"
        return "window:\(bundleID ?? "?"):\(title):\(suffix)"
    }

    // MARK: - Finder 界面控件（边栏 / 路径栏 / 工具栏）    // MARK: - Finder 界面控件（边栏 / 路径栏 / 工具栏）

    private func isFinderChrome(_ chain: [AXUIElement]) -> Bool {
        for element in chain {
            let role = stringAttribute(element, kAXRoleAttribute) ?? ""
            if role == "AXToolbar" {
                return true
            }
            if role == kAXListRole, isPathBarList(element) {
                return true
            }
            if role == kAXOutlineRole, isSidebarOutline(element) {
                return true
            }
        }
        // 兼容旧版 Finder：边栏位于 AXSplitter 第一个子区域
        for i in chain.indices where i > 0 {
            let role = stringAttribute(chain[i], kAXRoleAttribute) ?? ""
            if role == "AXSplitter", isFirstChild(chain[i - 1], of: chain[i]) {
                return true
            }
        }
        return false
    }

    private func resolveFinderChromeTarget(chain: [AXUIElement], point: CGPoint) -> ClassifiedTarget? {
        if let pathList = chain.first(where: isPathBarList) {
            if let (path, rect) = pathBarItem(list: pathList, at: point) {
                let target = HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "pathbar:\(path)")
                return ClassifiedTarget(target: target, frame: rect)
            }
            return makeOtherTarget(chain: chain, point: point)
        }

        if let row = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXRowRole }),
           let rect = frameAttribute(row)
        {
            let label = firstTextValue(in: row, depth: 0) ?? ""
            let target = HoverTarget(
                path: "",
                isDirectory: false,
                kind: .other,
                identifier: "sidebar:\(label):\(Int(rect.midY))"
            )
            return ClassifiedTarget(target: target, frame: rect)
        }

        if let button = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXButtonRole }) {
            guard isEnabled(button) else { return nil }
            let desc = stringAttribute(button, "AXDescription") ?? stringAttribute(button, kAXTitleAttribute) ?? ""
            let rect = frameAttribute(button)
            let suffix = rect.map { "\(Int($0.midX)),\(Int($0.midY))" } ?? "\(Int(point.x)),\(Int(point.y))"
            let label = desc.lowercased()
            let isNavigationButton = Self.navigationLabels.contains(label)
            let identifier = isNavigationButton ? "toolbar:\(desc)" : "toolbar:\(desc):\(suffix)"
            let target = HoverTarget(
                path: "",
                isDirectory: false,
                kind: .other,
                identifier: identifier,
                autoRepeat: isNavigationButton
            )
            return ClassifiedTarget(target: target, frame: rect)
        }
        return makeOtherTarget(chain: chain, point: point)
    }

    private func isEnabled(_ element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXEnabledAttribute as CFString, &value) == .success,
              let value else { return true }
        return (value as? Bool) ?? true
    }

    private func isPathBarList(_ element: AXUIElement) -> Bool {
        guard stringAttribute(element, kAXRoleAttribute) == kAXListRole else { return false }
        let desc = (stringAttribute(element, "AXDescription") ?? "").lowercased()
        return Self.pathBarDescriptions.contains(desc)
    }

    private func pathBarItem(list: AXUIElement, at point: CGPoint) -> (path: String, frame: CGRect)? {
        guard let children = childrenAttribute(list) else { return nil }
        var bestPath: String?
        var bestRect: CGRect?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for child in children {
            guard let url = urlAttribute(child, "AXURL"),
                  let path = resolvedFilePath(from: url),
                  let rect = frameAttribute(child)
            else { continue }
            let distance = distance(from: point, to: rect)
            if distance < bestDistance {
                bestDistance = distance
                bestPath = path
                bestRect = rect
            }
        }
        guard let path = bestPath, let rect = bestRect, bestDistance <= 12 else { return nil }
        return (path, rect)
    }

    private func isSidebarOutline(_ element: AXUIElement) -> Bool {
        guard stringAttribute(element, kAXRoleAttribute) == kAXOutlineRole else { return false }
        let desc = (stringAttribute(element, "AXDescription") ?? "").lowercased()
        return Self.sidebarOutlineDescriptions.contains(desc)
    }

    private func firstTextValue(in element: AXUIElement, depth: Int) -> String? {
        if depth > 4 { return nil }
        if let value = stringAttribute(element, kAXValueAttribute), !value.isEmpty { return value }
        if let title = stringAttribute(element, kAXTitleAttribute), !title.isEmpty { return title }
        if let children = childrenAttribute(element) {
            for child in children {
                if let value = firstTextValue(in: child, depth: depth + 1) { return value }
            }
        }
        return nil
    }

    // MARK: - 文件 / 文件夹

    private func resolveFileSystemTarget(
        chain: [AXUIElement],
        point: CGPoint,
        windowFrame: CGRect?,
        isFinder: Bool
    ) -> ClassifiedTarget? {
        for element in chain {
            let role = stringAttribute(element, kAXRoleAttribute) ?? ""
            if role == kAXWindowRole || role == kAXApplicationRole || role == "AXScrollArea" {
                break
            }
            guard Self.itemRoles.contains(role) else { continue }
            if let rect = frameAttribute(element) {
                // 只接受真正位于光标下的元素
                if distance(from: point, to: rect) > 2 { continue }
                // 排除覆盖大部分窗口的容器（避免整个窗口的 AXDocument/AXURL 被当成文件）
                if let windowFrame, windowFrame.width > 0, windowFrame.height > 0 {
                    let ratio = (rect.width * rect.height) / (windowFrame.width * windowFrame.height)
                    if ratio > 0.6 { continue }
                }
            }
            guard let url = urlAttribute(element, "AXURL") ?? documentURL(from: element) else { continue }
            if let target = makeContentTarget(from: url) {
                return ClassifiedTarget(target: target, frame: contentFrame(element: element, chain: chain, isFinder: isFinder))
            }
        }
        // Finder 列表/分栏视图：命中行的空白区域或其他列时，AXURL 在行的子元素上。
        if isFinder, let row = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXRowRole }) {
            if let target = contentTargetInFinderRow(row) {
                return ClassifiedTarget(target: target, frame: frameAttribute(row))
            }
        }
        return nil
    }

    /// 文件/文件夹作为“同一目标”的矩形范围：
    /// Finder 列表视图优先用整行（AXRow），图标视图用图标本身。
    private func contentFrame(element: AXUIElement, chain: [AXUIElement], isFinder: Bool) -> CGRect? {
        if isFinder {
            if let row = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXRowRole }),
               let rect = frameAttribute(row)
            {
                return rect
            }
            if let cell = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXCellRole }),
               let rect = frameAttribute(cell)
            {
                return rect
            }
        }
        return frameAttribute(element)
    }

    private func contentTargetInFinderRow(_ row: AXUIElement) -> HoverTarget? {
        if let url = urlAttribute(row, "AXURL"), let target = makeContentTarget(from: url) {
            return target
        }
        guard let cells = childrenAttribute(row) else { return nil }
        for cell in cells {
            if let url = urlAttribute(cell, "AXURL"), let target = makeContentTarget(from: url) {
                return target
            }
            for child in childrenAttribute(cell) ?? [] {
                if let url = urlAttribute(child, "AXURL"), let target = makeContentTarget(from: url) {
                    return target
                }
                for sub in childrenAttribute(child) ?? [] {
                    if let url = urlAttribute(sub, "AXURL"), let target = makeContentTarget(from: url) {
                        return target
                    }
                }
            }
        }
        return nil
    }

    private func makeContentTarget(from url: URL) -> HoverTarget? {
        guard url.isFileURL else { return nil }
        let path = resolvedFilePath(from: url) ?? url.path
        guard !path.isEmpty else { return nil }
        for prefix in Self.ignoredPathPrefixes where path.hasPrefix(prefix) {
            return nil
        }
        let fileURL = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let isDirectory = (try? fileURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? {
            var dir: ObjCBool = false
            FileManager.default.fileExists(atPath: path, isDirectory: &dir)
            return dir.boolValue
        }()
        return HoverTarget(path: path, isDirectory: isDirectory)
    }

    private func documentURL(from element: AXUIElement) -> URL? {
        guard let raw = stringAttribute(element, "AXDocument") ?? stringAttribute(element, "AXURL") else {
            return nil
        }
        if raw.hasPrefix("file:") {
            return URL(string: raw)
        }
        if raw.hasPrefix("/") {
            return URL(fileURLWithPath: raw)
        }
        return nil
    }

    // MARK: - 其他界面元素

    private func makeOtherTarget(chain: [AXUIElement], point: CGPoint) -> ClassifiedTarget? {
        // 密码框 / 文本输入框：任何情况下都不触发，避免误点后输入或泄漏。
        let insideSecure = chain.contains { element in
            let role = stringAttribute(element, kAXRoleAttribute) ?? ""
            let subrole = stringAttribute(element, kAXSubroleAttribute) ?? ""
            return TargetClassification.isSecureRole(role, subrole: subrole)
        }
        if insideSecure {
            return nil
        }

        let identity = Self.preferredIdentityRoles.lazy.compactMap { role in
            chain.first(where: { self.stringAttribute($0, kAXRoleAttribute) == role })
        }.first ?? chain.first

        guard let element = identity else {
            let fallback = HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "other:\(Int(point.x)),\(Int(point.y))")
            return ClassifiedTarget(target: fallback, frame: nil)
        }
        guard isEnabled(element) else { return nil }
        let role = stringAttribute(element, kAXRoleAttribute) ?? "AXElement"
        let subrole = stringAttribute(element, kAXSubroleAttribute) ?? ""
        let hasFileURL = (urlAttribute(element, "AXURL")?.isFileURL ?? false)
            || (documentURL(from: element)?.isFileURL ?? false)
        if TargetClassification.shouldBlockWorkflow(
            role: role,
            subrole: subrole,
            hasFileURL: hasFileURL,
            insideSecureField: insideSecure
        ) {
            return nil
        }
        let label = (stringAttribute(element, "AXDescription")
            ?? stringAttribute(element, kAXTitleAttribute)
            ?? stringAttribute(element, kAXValueAttribute)
            ?? "")
        let rect = frameAttribute(element)
        let suffix = rect.map { "\(Int($0.midX)),\(Int($0.midY))" } ?? "\(Int(point.x)),\(Int(point.y))"
        let truncated = String(label.prefix(48))
        let target = HoverTarget(
            path: "",
            isDirectory: false,
            kind: .other,
            identifier: "other:\(role):\(truncated):\(suffix)"
        )
        return ClassifiedTarget(target: target, frame: rect)
    }

    // MARK: - AX 属性读取

    private func boolAttribute(_ element: AXUIElement, _ name: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let value else { return nil }
        return value as? Bool
    }

    private func stringAttribute(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let value else { return nil }
        if let string = value as? String { return string }
        if let string = value as? NSString { return string as String }
        return nil
    }

    private func urlAttribute(_ element: AXUIElement, _ name: String) -> URL? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let value else { return nil }
        if let url = value as? URL { return url }
        if let url = value as? NSURL { return url as URL }
        if let string = value as? String, let url = URL(string: string) { return url }
        return nil
    }

    /// 路径栏的 AXURL 是 file reference URL（file:///.file/id=...），需转成普通路径。
    private func resolvedFilePath(from url: URL) -> String? {
        let nsURL = url as NSURL
        if let resolved = nsURL.filePathURL {
            let path = resolved.path
            if !path.isEmpty { return path }
        }
        let path = nsURL.path ?? ""
        return path.isEmpty ? nil : path
    }

    private func childrenAttribute(_ element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let value else { return nil }
        return value as? [AXUIElement]
    }

    private func frameAttribute(_ element: AXUIElement) -> CGRect? {
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(positionValue as! AXValue, .cgPoint, &point)
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }

    private func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }

    private func isFirstChild(_ child: AXUIElement, of parent: AXUIElement) -> Bool {
        guard let children = childrenAttribute(parent), let first = children.first else { return false }
        return CFEqual(first, child)
    }

    private func parent(of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }
}
