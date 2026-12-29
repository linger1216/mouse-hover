import Foundation

enum HoverTargetKind: Equatable, Hashable {
    case file
    case folder
    case sidebarItem
    case pathBarItem
    case navigationButton
}

struct HoverTarget: Equatable, Hashable {
    let path: String
    let isDirectory: Bool
    let kind: HoverTargetKind
    let identifier: String?

    init(path: String, isDirectory: Bool, kind: HoverTargetKind? = nil, identifier: String? = nil) {
        self.path = path
        self.isDirectory = isDirectory
        self.kind = kind ?? (isDirectory ? .folder : .file)
        self.identifier = identifier
    }
}

/// 纯逻辑悬停状态机：不依赖 AppKit、定时器，时间由调用方注入，便于单元测试。
struct HoverStateMachine {
    struct Configuration: Equatable {
        var hoverDelay: TimeInterval
        var cooldown: TimeInterval

        init(hoverDelay: TimeInterval = 0.3, cooldown: TimeInterval = 1.0) {
            self.hoverDelay = hoverDelay
            self.cooldown = cooldown
        }
    }

    enum Action: Equatable {
        case schedule(deadline: TimeInterval, target: HoverTarget)
        case cancel
        case fire(HoverTarget)
    }

    enum Event: Equatable {
        case mouseOnTarget(HoverTarget, modifiersSatisfied: Bool, now: TimeInterval)
        case mouseOffTarget(now: TimeInterval)
        case motionBegan(now: TimeInterval)
        case modifiers(satisfied: Bool, now: TimeInterval)
        case dragBegan(now: TimeInterval)
    }

    private(set) var config: Configuration
    private(set) var pendingTarget: HoverTarget?
    private(set) var timerStart: TimeInterval?
    private(set) var firedTarget: HoverTarget?
    private(set) var cooldownUntil: TimeInterval = -.infinity

    init(config: Configuration = Configuration()) {
        self.config = config
    }

    mutating func updateConfiguration(_ newConfig: Configuration) {
        config = newConfig
    }

    mutating func handle(_ event: Event) -> [Action] {
        switch event {
        case let .mouseOnTarget(target, satisfied, now):
            return mouseOnTarget(target, satisfied: satisfied, now: now)
        case let .mouseOffTarget(now):
            return mouseOffTarget(now: now)
        case .motionBegan:
            return motionBegan()
        case let .modifiers(satisfied, now):
            return modifiersChanged(satisfied: satisfied, now: now)
        case .dragBegan:
            return dragBegan()
        }
    }

    /// 定时器到点时调用；未满足延迟/已离开/冷却中则返回 nil。
    mutating func timerFired(at now: TimeInterval) -> Action? {
        guard let target = pendingTarget,
              let start = timerStart,
              firedTarget != target,
              now >= cooldownUntil,
              now + 0.05 >= start + config.hoverDelay
        else { return nil }
        cooldownUntil = now + config.cooldown
        firedTarget = target
        timerStart = nil
        return .fire(target)
    }

    /// 取消当前悬停并清除待触发/已触发状态（保留冷却）。
    mutating func resetPending() -> Action? {
        let wasPending = timerStart != nil
        pendingTarget = nil
        timerStart = nil
        firedTarget = nil
        return wasPending ? .cancel : nil
    }

    // MARK: - 事件处理

    private mutating func mouseOnTarget(_ target: HoverTarget, satisfied: Bool, now: TimeInterval) -> [Action] {
        // 已在当前目标触发过：离开前不重复触发。
        if firedTarget == target { return [] }

        if pendingTarget != target {
            pendingTarget = target
            firedTarget = nil
            timerStart = nil
            return startTimerIfNeeded(target: target, satisfied: satisfied, now: now)
        }

        // 同一目标上移动：若尚未计时（冷却结束、按键刚按下等）则补启动。
        if timerStart == nil {
            return startTimerIfNeeded(target: target, satisfied: satisfied, now: now)
        }
        return []
    }

    private mutating func startTimerIfNeeded(target: HoverTarget, satisfied: Bool, now: TimeInterval) -> [Action] {
        guard satisfied, firedTarget != target, now >= cooldownUntil else { return [] }
        timerStart = now
        return [.schedule(deadline: now + config.hoverDelay, target: target)]
    }

    private mutating func mouseOffTarget(now: TimeInterval) -> [Action] {
        let hadPending = pendingTarget != nil
        pendingTarget = nil
        timerStart = nil
        firedTarget = nil
        return hadPending ? [.cancel] : []
    }

    /// 鼠标滑动中暂停判断：取消待触发定时器，但保留当前悬停目标与已触发标记。
    private mutating func motionBegan() -> [Action] {
        guard timerStart != nil else { return [] }
        timerStart = nil
        return [.cancel]
    }

    private mutating func modifiersChanged(satisfied: Bool, now: TimeInterval) -> [Action] {
        guard let target = pendingTarget, firedTarget != target else { return [] }
        if satisfied {
            guard timerStart == nil else { return [] }
            return startTimerIfNeeded(target: target, satisfied: true, now: now)
        } else {
            guard timerStart != nil else { return [] }
            timerStart = nil
            return [.cancel]
        }
    }

    private mutating func dragBegan() -> [Action] {
        let hadPending = timerStart != nil
        pendingTarget = nil
        timerStart = nil
        firedTarget = nil
        return hadPending ? [.cancel] : []
    }
}
