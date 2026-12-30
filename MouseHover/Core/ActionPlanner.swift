import Foundation

/// 每个目标类型对应的触发动作。
struct TargetActions: Equatable {
    var file: TriggerAction
    var folder: TriggerAction
    var other: TriggerAction

    static let `default` = TargetActions(file: .doubleClick, folder: .doubleClick, other: .singleClick)

    func action(for kind: HoverTargetKind) -> TriggerAction? {
        switch kind {
        case .file: return file
        case .folder: return folder
        case .other: return other
        case .inactiveWindow: return nil
        }
    }

    static func legacy(from action: TriggerAction?) -> TargetActions {
        switch action {
        case .rightClick:
            return TargetActions(file: .rightClick, folder: .rightClick, other: .rightClick)
        case .singleClick:
            return TargetActions(file: .singleClick, folder: .singleClick, other: .singleClick)
        case .doubleClick, .none:
            return .default
        }
    }
}

/// 目标类型与动作绑定后的最终手势。
enum HoverGesture: Equatable {
    case singleClick
    case doubleClick
    case rightClick
    case activateWindow
}

enum ActionPlanner {
    static func action(for target: HoverTarget, actions: TargetActions) -> TriggerAction? {
        actions.action(for: target.kind)
    }

    static func gesture(for action: TriggerAction) -> HoverGesture {
        switch action {
        case .singleClick: return .singleClick
        case .doubleClick: return .doubleClick
        case .rightClick: return .rightClick
        }
    }

    static func plan(target: HoverTarget, actions: TargetActions) -> HoverGesture {
        if target.kind == .inactiveWindow { return .activateWindow }
        guard let action = action(for: target, actions: actions) else { return .singleClick }
        return gesture(for: action)
    }
}

protocol HoverActionPerforming {
    func perform(plan: HoverGesture, at point: CGPoint)
}
