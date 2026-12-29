import Foundation

/// 目标类型与触发动作绑定后的最终手势。
enum HoverGesture: Equatable {
    case singleClick
    case doubleClick
    case rightClick
    /// Finder 内容区文件：用默认应用打开（等价双击）。
    case finderFileOpen
    /// Finder 内容区文件夹：在当前 Finder 窗口进入（等价双击，且不新开窗口）。
    case finderFolderNavigate
}

enum ActionPlanner {
    static let finderBundleID = "com.apple.finder"

    /// 双击模式：文件/文件夹执行双击，其他界面元素执行单击。
    /// 右键模式：所有目标执行右键。
    static func plan(action: TriggerAction, target: HoverTarget, frontmostBundleID: String?) -> HoverGesture {
        switch action {
        case .rightClick:
            return .rightClick
        case .doubleClick:
            switch target.kind {
            case .file:
                return frontmostBundleID == finderBundleID ? .finderFileOpen : .doubleClick
            case .folder:
                return frontmostBundleID == finderBundleID ? .finderFolderNavigate : .doubleClick
            case .other:
                return .singleClick
            }
        }
    }
}
