import ApplicationServices
import Foundation

/// 通过 AXUIElement 解析鼠标下的 Finder 目标：
/// 文件/文件夹（内容区）、边栏项目、路径栏项目、工具栏返回/前进按钮。
final class FinderElementResolver {
    private static let maxDepth = 16
    private static let ignoredPathPrefixes = [
        "/System/Library/CoreServices/Finder.app/"
    ]
    private static let sidebarOutlineDescriptions = ["边栏", "Sidebar"]
    private static let pathBarDescriptions = ["路径", "Path"]
    private static let backLabels = ["返回", "back"]
    private static let forwardLabels = ["前进", "forward"]
    private static let navGroupDescriptions = ["返回/前进", "back/forward"]

    func resolve(at point: CGPoint) -> HoverTarget? {
        let systemWide = AXUIElementCreateSystemWide()
        var element: AXUIElement?
        let status = AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &element)
        guard status == .success, let start = element else { return nil }
        return resolve(startingAt: start, point: point)
    }

    private func resolve(startingAt start: AXUIElement, point: CGPoint) -> HoverTarget? {
        // 从命中元素向上收集祖先链，直到窗口。
        var chain: [AXUIElement] = []
        var current: AXUIElement? = start
        while let element = current, chain.count < Self.maxDepth {
            chain.append(element)
            let role = stringAttribute(element, kAXRoleAttribute) ?? ""
            if role == kAXWindowRole || role == kAXApplicationRole { break }
            current = parent(of: element)
        }

        // 边栏表头等非条目区域不触发。
        if chain.contains(where: { stringAttribute($0, "AXIdentifier") == "xSidebarHeader" }) {
            return nil
        }

        // 1) 路径栏（Finder 底部面包屑路径）
        if let pathList = chain.first(where: isPathBarList) {
            return resolvePathBarItem(list: pathList, at: point)
        }

        // 2) 工具栏：仅支持返回/前进导航按钮
        if chain.contains(where: { stringAttribute($0, kAXRoleAttribute) == "AXToolbar" }) {
            return resolveToolbarNavigation(chain: chain)
        }

        // 3) 边栏条目（个人收藏、位置、标签等）
        if isInSidebar(chain) {
            return resolveSidebarItem(chain: chain)
        }

        // 4) 内容区文件/文件夹
        for element in chain {
            guard let url = urlAttribute(element, "AXURL") else { continue }
            return makeContentTarget(from: url)
        }
        return nil
    }

    // MARK: - 路径栏

    private func isPathBarList(_ element: AXUIElement) -> Bool {
        guard stringAttribute(element, kAXRoleAttribute) == kAXListRole else { return false }
        let desc = stringAttribute(element, "AXDescription") ?? ""
        return Self.pathBarDescriptions.contains(desc)
    }

    private func resolvePathBarItem(list: AXUIElement, at point: CGPoint) -> HoverTarget? {
        guard let children = childrenAttribute(list) else { return nil }
        var bestPath: String?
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
            }
        }
        guard let path = bestPath, bestDistance <= 12 else { return nil }
        return HoverTarget(path: path, isDirectory: true, kind: .pathBarItem, identifier: "pathbar:\(path)")
    }

    // MARK: - 工具栏导航按钮

    private func resolveToolbarNavigation(chain: [AXUIElement]) -> HoverTarget? {
        guard let button = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXButtonRole }) else {
            return nil
        }
        let desc = stringAttribute(button, "AXDescription") ?? ""
        let title = stringAttribute(button, kAXTitleAttribute) ?? ""
        let label = (desc.isEmpty ? title : desc).lowercased()
        if Self.backLabels.contains(label) {
            return HoverTarget(path: "", isDirectory: false, kind: .navigationButton, identifier: "nav:back")
        }
        if Self.forwardLabels.contains(label) {
            return HoverTarget(path: "", isDirectory: false, kind: .navigationButton, identifier: "nav:forward")
        }
        // 兜底：位于“返回/前进”按钮组内时按左右位置判断
        if let group = chain.first(where: { element in
            let groupDesc = (stringAttribute(element, "AXDescription") ?? "").lowercased()
            return Self.navGroupDescriptions.contains(groupDesc)
        }),
           let buttonFrame = frameAttribute(button),
           let groupFrame = frameAttribute(group)
        {
            let isBack = buttonFrame.midX < groupFrame.midX
            return HoverTarget(
                path: "",
                isDirectory: false,
                kind: .navigationButton,
                identifier: isBack ? "nav:back" : "nav:forward"
            )
        }
        return nil
    }

    // MARK: - 边栏

    private func isInSidebar(_ chain: [AXUIElement]) -> Bool {
        for element in chain {
            let role = stringAttribute(element, kAXRoleAttribute) ?? ""
            if role == kAXOutlineRole {
                let desc = (stringAttribute(element, "AXDescription") ?? "").lowercased()
                if Self.sidebarOutlineDescriptions.contains(where: { $0.lowercased() == desc }) {
                    return true
                }
            }
        }
        // 兼容旧版 Finder：AXSplitter 第一个子区域为边栏
        for i in chain.indices {
            let role = stringAttribute(chain[i], kAXRoleAttribute) ?? ""
            if role == "AXSplitter", i > 0, isFirstChild(chain[i - 1], of: chain[i]) {
                return true
            }
        }
        return false
    }

    private func resolveSidebarItem(chain: [AXUIElement]) -> HoverTarget? {
        guard let row = chain.first(where: { stringAttribute($0, kAXRoleAttribute) == kAXRowRole }) else {
            return nil
        }
        guard let rect = frameAttribute(row), rect.width > 0, rect.height > 0 else { return nil }
        guard let label = firstTextValue(in: row, depth: 0), !label.isEmpty else { return nil }
        let identifier = "sidebar:\(label):\(Int(rect.midY))"
        return HoverTarget(path: "", isDirectory: false, kind: .sidebarItem, identifier: identifier)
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

    // MARK: - 内容区文件/文件夹

    private func makeContentTarget(from url: URL) -> HoverTarget? {
        guard url.isFileURL else { return nil }
        let path = resolvedFilePath(from: url) ?? url.path
        guard !path.isEmpty, path != "/" else { return nil }
        for prefix in Self.ignoredPathPrefixes where path.hasPrefix(prefix) {
            return nil
        }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? {
            var dir: ObjCBool = false
            FileManager.default.fileExists(atPath: path, isDirectory: &dir)
            return dir.boolValue
        }()
        return HoverTarget(path: path, isDirectory: isDirectory)
    }

    // MARK: - AX 属性读取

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

    private func parent(of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    private func isFirstChild(_ child: AXUIElement, of parent: AXUIElement) -> Bool {
        guard let children = childrenAttribute(parent), let first = children.first else { return false }
        return CFEqual(first, child)
    }
}
