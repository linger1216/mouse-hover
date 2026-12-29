import AppKit
import ApplicationServices
import CoreGraphics
import os

/// 事件驱动的悬停监听器：CGEventTap(listenOnly) + 通用 AX 目标解析 + 可取消定时器。
final class HoverMonitor {
    private static let logger = Logger(subsystem: "com.mousehover.app", category: "HoverMonitor")
    private static let axCacheInterval: TimeInterval = 0.15
    private static let axCachePointTolerance: CGFloat = 2
    private static let axMinDispatchInterval: TimeInterval = 0.025
    private static let settleInterval: TimeInterval = 0.1
    private static let movementThreshold: CGFloat = 1.5
    private static let autoRepeatInterval: TimeInterval = 0.4

    private let store: SettingsStore
    private let resolver = SystemTargetResolver()
    private let opener = OpenActionService()
    private let axQueue = DispatchQueue(label: "com.mousehover.ax", qos: .userInteractive)
    private var machine: HoverStateMachine

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var activationObserver: NSObjectProtocol?
    private var timerWork: DispatchWorkItem?
    private var timerGeneration = 0
    private var settleWork: DispatchWorkItem?
    private var settleGeneration = 0
    private var lastMousePoint: CGPoint?
    private var repeatWork: DispatchWorkItem?
    private var repeatGeneration = 0
    private var repeatTarget: HoverTarget?
    private var repeatPoint: CGPoint = .zero

    private struct ResolveCache {
        let point: CGPoint
        let time: TimeInterval
        let bundleID: String
        let target: HoverTarget?
    }
    private var lastResolve: ResolveCache?
    private var resolveGeneration = 0
    private var resolveInFlight = false
    private var queuedResolve: (point: CGPoint, time: TimeInterval, generation: Int, bundleID: String)?
    private var resolveThrottleWork: DispatchWorkItem?
    private var lastAXDispatchTime: TimeInterval = 0

    init(store: SettingsStore) {
        self.store = store
        self.machine = HoverStateMachine(config: Self.configuration(from: store))
        store.onChange = { [weak self] in self?.settingsDidChange() }
    }

    deinit {
        if let observer = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    // MARK: - 生命周期

    func start() {
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.handleAppActivation(bundleID: app?.bundleIdentifier)
        }
        ensureEventTapRunning()
    }

    func stop() {
        cancelTimer()
        cancelSettle()
        cancelRepeat()
        if let observer = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            activationObserver = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        runLoopSource = nil
        eventTap = nil
    }

    /// 权限授予后可再次调用以创建事件监听。
    func ensureEventTapRunning() {
        if eventTap != nil { return }
        guard PermissionService.isTrusted else {
            Self.logger.notice("辅助功能权限未授予，事件监听未启动")
            return
        }

        let mask: CGEventMask =
            (CGEventMask(1) << CGEventType.mouseMoved.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseDown.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseUp.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseDragged.rawValue) |
            (CGEventMask(1) << CGEventType.flagsChanged.rawValue) |
            (CGEventMask(1) << CGEventType.scrollWheel.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: Self.tapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Self.logger.error("创建 CGEventTap 失败（缺少辅助功能权限？）")
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = source
        Self.logger.notice("CGEventTap 已启动")
    }

    // MARK: - CGEventTap 回调

    private static let tapCallback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let monitor = Unmanaged<HoverMonitor>.fromOpaque(refcon).takeUnretainedValue()
        monitor.handleEvent(type: type, event: event)
        return Unmanaged.passUnretained(event)
    }

    private func handleEvent(type: CGEventType, event: CGEvent) {
        if event.getIntegerValueField(.eventSourceUserData) == OpenActionService.syntheticEventMagic {
            return
        }
        let now = Self.uptime()
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
        case .mouseMoved, .scrollWheel:
            handleMouseMotion(at: event.location, now: now)
        case .leftMouseDown, .leftMouseDragged:
            cancelSettle()
            cancelRepeat()
            apply(machine.handle(.dragBegan(now: now)))
        case .leftMouseUp:
            handleMouseMotion(at: event.location, now: now)
        case .flagsChanged:
            let satisfied = TriggerKeyMatcher.isSatisfied(required: store.triggerModifiers, flags: event.flags)
            if satisfied {
                let point = CGEvent(source: nil)?.location ?? event.location
                evaluate(at: point, flags: event.flags, now: now)
            } else {
                cancelRepeat()
                apply(machine.handle(.modifiers(satisfied: false, now: now)))
            }
        default:
            break
        }
    }

    /// 鼠标滑动期间不做判断：立即取消待触发，停稳 settleInterval 后才评估当前位置。
    private func handleMouseMotion(at point: CGPoint, now: TimeInterval) {
        if let last = lastMousePoint,
           hypot(point.x - last.x, point.y - last.y) < Self.movementThreshold
        {
            // 微小抖动不视为滑动，保留当前计时。
            return
        }
        lastMousePoint = point
        cancelRepeat()
        // 滑动开始：作废仍在飞行中的旧位置 AX 查询结果，避免旧目标在光标移走后生效
        resolveGeneration += 1
        queuedResolve = nil
        resolveThrottleWork?.cancel()
        resolveThrottleWork = nil
        lastResolve = nil
        apply(machine.handle(.motionBegan(now: now)))

        cancelSettle()
        settleGeneration += 1
        let generation = settleGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.settleGeneration == generation else { return }
            self.settleWork = nil
            let settlePoint = self.lastMousePoint ?? point
            let flags = CGEventSource.flagsState(.combinedSessionState)
            self.evaluate(at: settlePoint, flags: flags, now: Self.uptime())
        }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleInterval, execute: work)
    }

    private func cancelSettle() {
        settleGeneration += 1
        settleWork?.cancel()
        settleWork = nil
    }

    private func handleAppActivation(bundleID: String?) {
        // 前台 App 切换时取消任何待触发状态；新 App 是否在生效列表由下次移动/评估判断。
        cancelRepeat()
        apply(machine.handle(.mouseOffTarget(now: Self.uptime())))
        lastResolve = nil
    }

    // MARK: - 评估与 AX 解析

    private func evaluate(at point: CGPoint, flags: CGEventFlags, now: TimeInterval) {
        guard store.enabled else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        guard let bundleID = effectiveFrontmostBundleID() else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        guard !isLeftMouseButtonDown() else {
            apply(machine.handle(.dragBegan(now: now)))
            return
        }
        guard TriggerKeyMatcher.isSatisfied(required: store.triggerModifiers, flags: flags) else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }

        if let cache = lastResolve,
           cache.bundleID == bundleID,
           hypot(point.x - cache.point.x, point.y - cache.point.y) < Self.axCachePointTolerance,
           now - cache.time < Self.axCacheInterval
        {
            applyResolved(cache.target, now: now)
            return
        }

        resolveGeneration += 1
        queuedResolve = (point, now, resolveGeneration, bundleID)
        scheduleResolveIfIdle()
    }

    /// 去抖后启动 AX 查询：限制最小间隔，且只保留最新位置。
    private func scheduleResolveIfIdle() {
        guard !resolveInFlight, queuedResolve != nil else { return }
        let wait = max(0, Self.axMinDispatchInterval - (Self.uptime() - lastAXDispatchTime))
        if wait > 0 {
            guard resolveThrottleWork == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                self?.resolveThrottleWork = nil
                self?.serviceQueuedResolve()
            }
            resolveThrottleWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
        } else {
            serviceQueuedResolve()
        }
    }

    /// 在后台串行队列执行 AX 查询，避免阻塞主线程；只应用最新一次请求的结果。
    private func serviceQueuedResolve() {
        guard !resolveInFlight, let request = queuedResolve else { return }
        queuedResolve = nil
        resolveInFlight = true
        lastAXDispatchTime = Self.uptime()

        axQueue.async { [weak self] in
            guard let self else { return }
            let target = self.resolver.resolve(at: request.point, frontmostBundleID: request.bundleID)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.resolveInFlight = false
                if request.generation == self.resolveGeneration {
                    let now = Self.uptime()
                    self.lastResolve = ResolveCache(point: request.point, time: now, bundleID: request.bundleID, target: target)
                    self.applyResolved(target, now: now)
                }
                self.scheduleResolveIfIdle()
            }
        }
    }

    private func applyResolved(_ resolved: HoverTarget?, now: TimeInterval) {
        Self.logger.debug("applyResolved kind=\(resolved.map { String(describing: $0.kind) } ?? "nil", privacy: .public) id=\(resolved?.identifier ?? "-", privacy: .public) path=\(resolved?.path ?? "", privacy: .public)")
        guard store.enabled, effectiveFrontmostBundleID() != nil, !isLeftMouseButtonDown() else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        let currentFlags = CGEventSource.flagsState(.combinedSessionState)
        guard TriggerKeyMatcher.isSatisfied(required: store.triggerModifiers, flags: currentFlags) else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        guard let target = resolved, passesFilter(target) else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        apply(machine.handle(.mouseOnTarget(target, modifiersSatisfied: true, now: now)))
    }

    private func passesFilter(_ target: HoverTarget) -> Bool {
        OpenTargetFilter.shouldOpen(target: target, options: store.openTargetOptions)
    }

    // MARK: - 动作执行

    private func apply(_ actions: [HoverStateMachine.Action]) {
        for action in actions {
            apply(action)
        }
    }

    private func apply(_ action: HoverStateMachine.Action) {
        switch action {
        case let .schedule(deadline, _):
            cancelTimer()
            let now = Self.uptime()
            timerGeneration += 1
            let generation = timerGeneration
            let delay = max(0, deadline - now)
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.timerGeneration == generation else { return }
                self.timerWork = nil
                self.timerDidFire()
            }
            timerWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)

        case .cancel:
            cancelTimer()

        case let .fire(target):
            cancelTimer()
            Self.logger.debug("触发目标: kind=\(String(describing: target.kind), privacy: .public) id=\(target.identifier ?? "-", privacy: .public) path=\(target.path, privacy: .public)")
            guard effectiveFrontmostBundleID() != nil else { return }
            let point = CGEvent(source: nil)?.location ?? .zero
            let plan = ActionPlanner.plan(target: target, actions: store.targetActions)
            opener.perform(plan: plan, at: point)
            if target.autoRepeat {
                scheduleAutoRepeat(for: target, at: point)
            }
        }
    }

    private func cancelTimer() {
        timerGeneration += 1
        timerWork?.cancel()
        timerWork = nil
    }

    // MARK: - 自动重复（返回/前进按钮）

    private func cancelRepeat() {
        repeatGeneration += 1
        repeatWork?.cancel()
        repeatWork = nil
        repeatTarget = nil
    }

    private func scheduleAutoRepeat(for target: HoverTarget, at point: CGPoint) {
        cancelRepeat()
        repeatTarget = target
        repeatPoint = point
        repeatGeneration += 1
        let generation = repeatGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.repeatGeneration == generation else { return }
            self.repeatWork = nil
            self.performAutoRepeat(generation: generation)
        }
        repeatWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.autoRepeatInterval, execute: work)
    }

    private func performAutoRepeat(generation: Int) {
        guard let target = repeatTarget,
              store.enabled,
              let bundleID = effectiveFrontmostBundleID(),
              !isLeftMouseButtonDown()
        else {
            cancelRepeat()
            return
        }
        let currentPoint = CGEvent(source: nil)?.location ?? repeatPoint
        guard hypot(currentPoint.x - repeatPoint.x, currentPoint.y - repeatPoint.y) < 2 else {
            cancelRepeat()
            return
        }
        let flags = CGEventSource.flagsState(.combinedSessionState)
        guard TriggerKeyMatcher.isSatisfied(required: store.triggerModifiers, flags: flags) else {
            cancelRepeat()
            return
        }
        let point = repeatPoint
        axQueue.async { [weak self] in
            let resolved = self?.resolver.resolve(at: point, frontmostBundleID: bundleID)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.repeatGeneration == generation else { return }
                guard let resolved,
                      resolved == target,
                      resolved.autoRepeat,
                      self.effectiveFrontmostBundleID() == bundleID,
                      self.passesFilter(resolved)
                else {
                    self.cancelRepeat()
                    return
                }
                self.opener.perform(plan: ActionPlanner.plan(target: resolved, actions: self.store.targetActions), at: point)
                self.scheduleAutoRepeat(for: resolved, at: point)
            }
        }
    }

    private func timerDidFire() {
        let now = Self.uptime()
        if let pending = machine.pendingTarget,
           pending.kind != .other,
           !pending.path.isEmpty,
           !FileManager.default.fileExists(atPath: pending.path)
        {
            Self.logger.info("目标已不存在，取消触发: \(pending.path, privacy: .public)")
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        if let action = machine.timerFired(at: now) {
            apply(action)
        }
    }

    private func settingsDidChange() {
        machine.updateConfiguration(Self.configuration(from: store))
        cancelSettle()
        cancelRepeat()
        if let action = machine.resetPending() {
            apply(action)
        } else {
            cancelTimer()
        }
        lastResolve = nil
    }

    // MARK: - 辅助

    private static func configuration(from store: SettingsStore) -> HoverStateMachine.Configuration {
        HoverStateMachine.Configuration(
            hoverDelay: Double(store.hoverDelayMs) / 1000.0,
            cooldown: 1.0
        )
    }

    private static func uptime() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    private static let excludedBundleIDs: Set<String> = ["com.apple.loginwindow", "com.mousehover.app"]

    /// 当前前台 App 命中生效范围时返回其 bundleIdentifier。
    private func effectiveFrontmostBundleID() -> String? {
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              let bundleID = frontmost.bundleIdentifier,
              bundleID != Bundle.main.bundleIdentifier,
              !Self.excludedBundleIDs.contains(bundleID),
              store.effectiveBundleIDs.contains(bundleID)
        else { return nil }
        return bundleID
    }

    private func isLeftMouseButtonDown() -> Bool {
        CGEventSource.buttonState(.combinedSessionState, button: .left)
    }
}
