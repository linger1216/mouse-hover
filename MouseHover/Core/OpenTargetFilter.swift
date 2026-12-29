import Foundation

/// 打开目标配置（复选框）：文件、文件夹、边栏项目、路径栏项目、工具栏导航按钮。
struct OpenTargetOptions: Equatable {
    var openFiles: Bool = true
    var openFolders: Bool = true
    var openSidebarItems: Bool = false
    var openPathBarItems: Bool = false
    var openNavigationButtons: Bool = false
    var fileExtensions: [String] = []
}

enum OpenTargetFilter {
    /// 解析 UI 输入：逗号/空格（含全角逗号、顿号）分隔，去点、小写、去重。
    static func parseExtensions(from text: String) -> [String] {
        normalize(text.components(separatedBy: CharacterSet(charactersIn: ",，、 \t\n\r")))
    }

    /// 规范化后缀数组：去空白、去前导点、小写、去重并保持顺序。
    static func normalize(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            var value = item.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            while value.hasPrefix(".") { value.removeFirst() }
            guard !value.isEmpty, seen.insert(value).inserted else { continue }
            result.append(value)
        }
        return result
    }

    /// 判断悬停目标是否在“打开目标”勾选范围内。后缀过滤仅对文件生效。
    static func shouldOpen(target: HoverTarget, options: OpenTargetOptions) -> Bool {
        switch target.kind {
        case .file:
            guard options.openFiles else { return false }
            return matchesExtension(
                fileExtension: URL(fileURLWithPath: target.path).pathExtension,
                extensions: options.fileExtensions
            )
        case .folder:
            return options.openFolders
        case .sidebarItem:
            return options.openSidebarItems
        case .pathBarItem:
            return options.openPathBarItems
        case .navigationButton:
            return options.openNavigationButtons
        }
    }

    private static func matchesExtension(fileExtension: String, extensions: [String]) -> Bool {
        let normalized = normalize(extensions)
        if normalized.isEmpty { return true }
        let ext = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        guard !ext.isEmpty else { return false }
        return normalized.contains(ext)
    }
}
