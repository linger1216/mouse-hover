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
    private static let activationGraceInterval: TimeInterval = 0.5
    private static let activationContinuationDelay: TimeInterval = 0.18
    private static let flickCooldown: TimeInterval = 1.0
    private static let flickCooldownNoTriggerKey: TimeInterval = 1.5
    /// 手势起止点与目标控件矩形的允许外扩边距。
    private static let flickFrameMargin: CGFloat = 6
    /// 垂直摆动允许超过目标高度的最小值（列表行只有约 20pt 高）。
    private static let flickMinVerticalAllowance: CGFloat = 20
    /// 目标没有矩形信息时的保守上限。
    private static let flickFallbackMaxWidth: CGFloat = 80
    private static let flickFallbackMaxHeight: CGFloat = 12

    private let store: SettingsStore
    private let resolver: HoverTargetResolving
    private let opener: HoverActionPerforming
    private let axQueue = DispatchQueue(label: "com.mousehover.ax", qos: .userInteractive)
    private let frontmostBundleIDProvider: () -> String?
    private let flagsProvider: () -> CGEventFlags
    private let leftMouseDownProvider: () -> Bool
    private let mouseLocationProvider: () -> CGPoint
    private let cursorFeedback: (CGPoint) -> Void
    private var machine: HoverStateMachine

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var activationObserver: NSObjectProtocol?
    private var appActiveObserver: NSObjectProtocol?
    private var pausedUntil: TimeInterval = -.infinity
    private var pauseWork: DispatchWorkItem?
    private var activationGraceUntil: TimeInterval = -.infinity
    private var activationContinuationWork: DispatchWorkItem?
    var onStateChange: (() -> Void)?

    var isEventTapRunning: Bool { eventTap != nil }
    var isPaused: Bool { Self.uptime() < pausedUntil }

    struct Diagnostics {
        let isEventTapRunning: Bool
        let isPaused: Bool
        let tapDisabledCount: Int
        let lastResolveMs: Double
        let lastResolveSummary: String
        let lastFireSummary: String
        let lastError: String?
    }

    var diagnostics: Diagnostics {
        Diagnostics(
            isEventTapRunning: eventTap != nil,
            isPaused: isPaused,
            tapDisabledCount: tapDisabledCount,
            lastResolveMs: lastResolveMs,
            lastResolveSummary: lastResolveSummary,
            lastFireSummary: lastFireSummary,
            lastError: lastError
        )
    }
    private var timerWork: DispatchWorkItem?
    private var timerGeneration = 0
    private var settleWork: DispatchWorkItem?
    private var settleGeneration = 0
    private var lastMousePoint: CGPoint?
    private var repeatWork: DispatchWorkItem?
    private var repeatGeneration = 0
    private var repeatTarget: HoverTarget?
    private var repeatPoint: CGPoint = .zero
    private var flickDetector = FlickDetector()
    private var lastFlickTarget: HoverTarget?
    private var lastFlickFireTime: TimeInterval = -.infinity

    // 诊断信息（不含触发历史）
    private var lastResolveMs: Double = 0
    private var lastResolveSummary: String = "-"
    private var lastFireSummary: String = "-"
    private var tapDisabledCount = 0
    private var lastError: String?

    private struct ResolveCache {
        let point: CGPoint
        let time: TimeInterval
        let resolution: HoverResolution
    }
    private var lastResolve: ResolveCache?
    private var resolveGeneration = 0
    private var resolveInFlight = false
    private var queuedResolve: (point: CGPoint, time: TimeInterval, generation: Int)?
    private var resolveThrottleWork: DispatchWorkItem?
    private var lastAXDispatchTime: TimeInterval = 0

    init(
        store: SettingsStore,
        resolver: HoverTargetResolving = SystemTargetResolver(),
        opener: HoverActionPerforming = OpenActionService(),
        frontmostBundleIDProvider: @escaping () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier },
        flagsProvider: @escaping () -> CGEventFlags = { CGEventSource.flagsState(.combinedSessionState) },
        leftMouseDownProvider: @escaping () -> Bool = { CGEventSource.buttonState(.combinedSessionState, button: .left) },
        mouseLocationProvider: @escaping () -> CGPoint = { CGEvent(source: nil)?.location ?? .zero },
        cursorFeedback: @escaping (CGPoint) -> Void = { CursorFeedback.shared.show(at: $0) }
    ) {
        self.store = store
        self.resolver = resolver
        self.opener = opener
        self.frontmostBundleIDProvider = frontmostBundleIDProvider
        self.flagsProvider = flagsProvider
        self.leftMouseDownProvider = leftMouseDownProvider
        self.mouseLocationProvider = mouseLocationProvider
        self.cursorFeedback = cursorFeedback
        self.machine = HoverStateMachine(config: Self.configuration(from: store))
        store.onChange = { [weak self] in self?.settingsDidChange() }
    }

    deinit {
        if let observer = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let observer = appActiveObserver {
            NotificationCenter.default.removeObserver(observer)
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
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.ensureEventTapRunning()
        }
        ensureEventTapRunning()
    }

    func stop() {
        cancelTimer()
        cancelSettle()
        cancelRepeat()
        cancelActivationContinuation()
        pauseWork?.cancel()
        pauseWork = nil
        if let observer = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            activationObserver = nil
        }
        if let observer = appActiveObserver {
            NotificationCenter.default.removeObserver(observer)
            appActiveObserver = nil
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
            lastError = "accessibility_permission_missing"
            onStateChange?()
            return
        }

        let mask: CGEventMask =
            (CGEventMask(1) << CGEventType.mouseMoved.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseDown.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseUp.rawValue) |
            (CGEventMask(1) << CGEventType.leftMouseDragged.rawValue) |
            (CGEventMask(1) << CGEventType.flagsChanged.rawValue) |
            (CGEventMask(1) << CGEventType.scrollWheel.rawValue) |
            (CGEventMask(1) << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: Self.tapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Self.logger.error("创建 CGEventTap 失败（缺少辅助功能权限？）")
            lastError = "event_tap_create_failed"
            onStateChange?()
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = source
        lastError = nil
        Self.logger.notice("CGEventTap 已启动")
        onStateChange?()
    }

    // MARK: - 暂停

    func pause(for duration: TimeInterval) {
        let now = Self.uptime()
        pausedUntil = now + duration
        pauseWork?.cancel()
        cancelTimer()
        cancelSettle()
        cancelRepeat()
        cancelActivationContinuation()
        apply(machine.handle(.mouseOffTarget(now: now)))
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pauseWork = nil
            self.pausedUntil = -.infinity
            self.onStateChange?()
        }
        pauseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        onStateChange?()
    }

    func resume() {
        pauseWork?.cancel()
        pauseWork = nil
        pausedUntil = -.infinity
        onStateChange?()
    }

    // MARK: - CGEventTap 回调

    private static let tapCallback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let monitor = Unmanaged<HoverMonitor>.fromOpaque(refcon).takeUnretainedValue()
        monitor.handleEvent(type: type, event: event)
        return Unmanaged.passUnretained(event)
    }

    func handleEvent(type: CGEventType, event: CGEvent) {
        if event.getIntegerValueField(.eventSourceUserData) == OpenActionService.syntheticEventMagic {
            return
        }
        let now = Self.uptime()
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            tapDisabledCount += 1
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
        case .mouseMoved:
            var flickDetected = false
            if store.triggerMode == .dwell {
                flickDetector.reset()
            } else {
                flickDetector.updateConfiguration(.resolve(noTriggerKey: store.triggerModifiers.isEmpty))
                flickDetected = flickDetector.add(x: event.location.x, y: event.location.y, time: now)
            }
            handleMouseMotion(at: event.location, now: now)
            if flickDetected {
                handleFlick(at: event.location, now: now)
            }
        case .scrollWheel:
            flickDetector.reset()
            handleMouseMotion(at: event.location, now: now)
        case .leftMouseDown, .leftMouseDragged:
            cancelSettle()
            cancelRepeat()
            cancelActivationContinuation()
            apply(machine.handle(.dragBegan(now: now)))
        case .leftMouseUp:
            handleMouseMotion(at: event.location, now: now)
        case .keyDown:
            handleHotkey(event)
        case .flagsChanged:
            let satisfied = TriggerKeyMatcher.isSatisfied(
                required: store.triggerModifiers,
                flags: event.flags,
                strict: store.strictTriggerModifiers
            )
            if satisfied {
                let point = mouseLocationProvider()
                evaluate(at: point, flags: event.flags, now: now)
            } else {
                cancelRepeat()
                cancelActivationContinuation()
                apply(machine.handle(.modifiers(satisfied: false, now: now)))
            }
        default:
            break
        }
    }

    /// 全局启用/停用快捷键：按一次启用，再按一次停用。
    private func handleHotkey(_ event: CGEvent) {
        guard !store.isRecordingHotkey, let hotkey = store.hotkey else { return }
        guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
        let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let modifiers = ModifierSet(flags: event.flags)
        guard hotkey.matches(keyCode: keyCode, modifiers: modifiers) else { return }
        if store.enabled {
            store.enabled = false
        } else {
            resume()
            store.enabled = true
        }
        onStateChange?()
    }

    // MARK: - 快速左右滑动触发

    private func handleFlick(at point: CGPoint, now: TimeInterval) {
        guard store.enabled, !isPaused, !isLeftMouseButtonDown() else { return }
        guard store.triggerMode == .flick || store.triggerMode == .both else { return }
        cancelSettle()
        if let action = machine.resetPending() {
            apply(action)
        }
        // 独立于 settle 解析：滑动检测后的后续鼠标移动不能取消失效本次滑动触发。
        let gesture = flickDetector.lastGesture
        axQueue.async { [weak self] in
            guard let self else { return }
            let resolution = self.resolver.resolveHover(at: point)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.applyFlickResolved(resolution, gesture: gesture, now: Self.uptime())
            }
        }
    }

    private func applyFlickResolved(_ resolution: HoverResolution, gesture: FlickGesture?, now: TimeInterval) {
        guard store.enabled, !isPaused, !isLeftMouseButtonDown() else { return }
        // 手势必须落在同一目标上：起点和终点都在该目标控件矩形内，
        // 且垂直摆动不超过该控件高度（列表行约 20pt 高，图标视图约 64pt）。
        if let gesture {
            if let frame = resolution.frame {
                let expanded = frame.insetBy(dx: -Self.flickFrameMargin, dy: -Self.flickFrameMargin)
                guard expanded.contains(gesture.start), expanded.contains(gesture.end) else { return }
                let allowedHeight = max(frame.height, Self.flickMinVerticalAllowance) + Self.flickFrameMargin * 2
                guard gesture.bounds.height <= allowedHeight else { return }
            } else if gesture.bounds.width > Self.flickFallbackMaxWidth
                || gesture.bounds.height > Self.flickFallbackMaxHeight
            {
                return
            }
        }
        let cooldown = store.triggerModifiers.isEmpty ? Self.flickCooldownNoTriggerKey : Self.flickCooldown
        guard now - lastFlickFireTime >= cooldown else { return }
        guard let bundleID = resolution.bundleID, store.isAppEffective(bundleID),
              store.actionOverride(for: bundleID) != .disabled,
              let target = resolution.target, passesFilter(target) else { return }
        // 同一目标滑动触发后，需先移开再回到该目标才能再次滑动触发。
        if let last = lastFlickTarget, last == target { return }
        let flags = flagsProvider()
        guard TriggerKeyMatcher.isSatisfied(
            required: store.triggerModifiers,
            flags: flags,
            strict: store.strictTriggerModifiers
        ) else { return }
        if target.kind != .inactiveWindow, frontmostBundleIDProvider() != bundleID { return }
        lastFlickFireTime = now
        lastFlickTarget = target
        let point = mouseLocationProvider()
        if target.kind == .inactiveWindow {
            opener.perform(plan: .activateWindow, at: point)
        } else {
            let plan = plannedGesture(for: target, bundleID: bundleID)
            opener.perform(plan: plan, at: point)
        }
        recordFire(target)
        emitFeedback()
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
        cancelActivationContinuation()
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
            let flags = flagsProvider()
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
        if eventTap == nil { ensureEventTapRunning() }
        // 前台 App 切换时取消任何待触发状态；新 App 是否在生效列表由下次移动/评估判断。
        cancelRepeat()
        cancelActivationContinuation()
        flickDetector.reset()
        lastFlickTarget = nil
        apply(machine.handle(.mouseOffTarget(now: Self.uptime())))
        lastResolve = nil
    }

    // MARK: - 评估与 AX 解析

    private func evaluate(at point: CGPoint, flags: CGEventFlags, now: TimeInterval) {
        guard store.enabled, !isPaused else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        guard !isLeftMouseButtonDown() else {
            apply(machine.handle(.dragBegan(now: now)))
            return
        }
        guard TriggerKeyMatcher.isSatisfied(
            required: store.triggerModifiers,
            flags: flags,
            strict: store.strictTriggerModifiers
        ) else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }

        if let cache = lastResolve,
           hypot(point.x - cache.point.x, point.y - cache.point.y) < Self.axCachePointTolerance,
           now - cache.time < Self.axCacheInterval
        {
            applyResolved(cache.resolution, now: now)
            return
        }

        resolveGeneration += 1
        queuedResolve = (point, now, resolveGeneration)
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
            let resolveStart = Self.uptime()
            let resolution = self.resolver.resolveHover(at: request.point)
            let elapsedMs = (Self.uptime() - resolveStart) * 1000
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.resolveInFlight = false
                self.lastResolveMs = elapsedMs
                self.lastResolveSummary = Self.describeResolution(resolution, elapsedMs: elapsedMs)
                if request.generation == self.resolveGeneration {
                    let now = Self.uptime()
                    self.lastResolve = ResolveCache(point: request.point, time: now, resolution: resolution)
                    self.applyResolved(resolution, now: now)
                }
                self.scheduleResolveIfIdle()
            }
        }
    }

    private func applyResolved(_ resolution: HoverResolution?, now: TimeInterval) {
        let resolved = resolution?.target
        if let last = lastFlickTarget, resolved != last {
            lastFlickTarget = nil
        }
        Self.logger.debug("applyResolved kind=\(resolved.map { String(describing: $0.kind) } ?? "nil", privacy: .public) id=\(resolved?.identifier ?? "-", privacy: .public) path=\(resolved?.path ?? "", privacy: .public) bundle=\(resolution?.bundleID ?? "-", privacy: .public) inactive=\(resolution?.isInactiveWindow ?? false, privacy: .public)")
        guard store.enabled, !isPaused, !isLeftMouseButtonDown() else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        let currentFlags = flagsProvider()
        guard TriggerKeyMatcher.isSatisfied(
            required: store.triggerModifiers,
            flags: currentFlags,
            strict: store.strictTriggerModifiers
        ) else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        guard let resolution,
              let bundleID = resolution.bundleID,
              let target = resolution.target
        else {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        if store.actionOverride(for: bundleID) == .disabled {
            apply(machine.handle(.mouseOffTarget(now: now)))
            return
        }
        if target.kind == .inactiveWindow {
            let allowed = store.activateAnyAppWindow || store.isAppEffective(bundleID)
            guard allowed, store.isAppEffective(bundleID) || (store.activateAnyAppWindow && !Self.isExcluded(bundleID)) else {
                apply(machine.handle(.mouseOffTarget(now: now)))
                return
            }
        } else {
            guard store.isAppEffective(bundleID) else {
                apply(machine.handle(.mouseOffTarget(now: now)))
                return
            }
            // 普通目标必须来自当前前台 App；未激活窗口由窗口激活流程处理。
            if frontmostBundleIDProvider() != bundleID {
                apply(machine.handle(.mouseOffTarget(now: now)))
                return
            }
            // 激活窗口后的短暂保护期内不触发普通动作。
            if now < activationGraceUntil {
                apply(machine.handle(.mouseOffTarget(now: now)))
                return
            }
        }
        guard passesFilter(target) else {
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
            // 仅滑动触发模式：不执行停留触发
            if store.triggerMode == .flick { return }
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
            guard !isPaused else { return }
            Self.logger.debug("触发目标: kind=\(String(describing: target.kind), privacy: .public) id=\(target.identifier ?? "-", privacy: .public) path=\(target.path, privacy: .public)")
            let point = mouseLocationProvider()
            if target.kind == .inactiveWindow {
                let now = Self.uptime()
                activationGraceUntil = now + Self.activationGraceInterval
                opener.perform(plan: .activateWindow, at: point)
                recordFire(target)
                emitFeedback()
                if store.continueActionAfterActivation {
                    scheduleActivationContinuation(at: point)
                }
                return
            }
            guard let frontBundleID = frontmostBundleIDProvider(),
                  store.isAppEffective(frontBundleID)
            else { return }
            let plan = plannedGesture(for: target, bundleID: frontBundleID)
            opener.perform(plan: plan, at: point)
            recordFire(target)
            if target.autoRepeat {
                scheduleAutoRepeat(for: target, at: point)
            } else {
                emitFeedback()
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
        let interval = Double(store.autoRepeatIntervalMs) / 1000.0
        DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: work)
    }

    private func performAutoRepeat(generation: Int) {
        guard let target = repeatTarget,
              store.enabled,
              !isPaused,
              !isLeftMouseButtonDown()
        else {
            cancelRepeat()
            return
        }
        let currentPoint = mouseLocationProvider()
        guard hypot(currentPoint.x - repeatPoint.x, currentPoint.y - repeatPoint.y) < 2 else {
            cancelRepeat()
            return
        }
        let flags = flagsProvider()
        guard TriggerKeyMatcher.isSatisfied(
            required: store.triggerModifiers,
            flags: flags,
            strict: store.strictTriggerModifiers
        ) else {
            cancelRepeat()
            return
        }
        let point = repeatPoint
        axQueue.async { [weak self] in
            let resolution = self?.resolver.resolveHover(at: point)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.repeatGeneration == generation else { return }
                guard let resolution,
                      !resolution.isInactiveWindow,
                      let bundleID = resolution.bundleID,
                      self.store.isAppEffective(bundleID),
                      frontmostBundleIDProvider() == bundleID,
                      let resolved = resolution.target,
                      resolved == target,
                      resolved.autoRepeat,
                      self.passesFilter(resolved)
                else {
                    self.cancelRepeat()
                    return
                }
                let plan = self.plannedGesture(for: resolved, bundleID: bundleID)
                self.opener.perform(plan: plan, at: point)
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
        cancelActivationContinuation()
        flickDetector.reset()
        lastFlickTarget = nil
        if let action = machine.resetPending() {
            apply(action)
        } else {
            cancelTimer()
        }
        lastResolve = nil
        onStateChange?()
    }

    private func plannedGesture(for target: HoverTarget, bundleID: String) -> HoverGesture {
        switch store.actionOverride(for: bundleID) {
        case .singleClick: return .singleClick
        case .doubleClick: return .doubleClick
        case .rightClick: return .rightClick
        case .disabled, .inherit:
            return ActionPlanner.plan(target: target, actions: store.targetActions)
        }
    }

    // MARK: - 激活窗口后续动作

    private func scheduleActivationContinuation(at point: CGPoint) {
        cancelActivationContinuation()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.activationContinuationWork = nil
            self.performActivationContinuation(at: point)
        }
        activationContinuationWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.activationContinuationDelay, execute: work)
    }

    private func cancelActivationContinuation() {
        activationContinuationWork?.cancel()
        activationContinuationWork = nil
    }

    private func performActivationContinuation(at point: CGPoint) {
        guard store.enabled, !isPaused, !isLeftMouseButtonDown() else { return }
        let current = mouseLocationProvider()
        guard hypot(current.x - point.x, current.y - point.y) < 4 else { return }
        let flags = flagsProvider()
        guard TriggerKeyMatcher.isSatisfied(
            required: store.triggerModifiers,
            flags: flags,
            strict: store.strictTriggerModifiers
        ) else { return }
        axQueue.async { [weak self] in
            guard let self else { return }
            let resolution = self.resolver.resolveHover(at: current)
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      !resolution.isInactiveWindow,
                      let bundleID = resolution.bundleID,
                      self.store.isAppEffective(bundleID),
                      frontmostBundleIDProvider() == bundleID,
                      let target = resolution.target,
                      target.kind != .inactiveWindow,
                      self.passesFilter(target)
                else { return }
                let plan = self.plannedGesture(for: target, bundleID: bundleID)
                self.opener.perform(plan: plan, at: current)
            }
        }
    }

    // MARK: - 触发反馈 / 诊断

    private func recordFire(_ target: HoverTarget) {
        let detail = target.kind == .other ? (target.identifier ?? target.path) : target.path
        lastFireSummary = "\(String(describing: target.kind)) \(detail)"
    }

    private func emitFeedback() {
        guard store.feedbackEnabled else { return }
        NotificationCenter.default.post(name: .mouseHoverDidFire, object: nil)
        FeedbackService.shared.play()
        cursorFeedback(mouseLocationProvider())
    }

    private static func describeResolution(_ resolution: HoverResolution, elapsedMs: Double) -> String {
        let ms = String(format: "%.1f", elapsedMs)
        guard let target = resolution.target else {
            return "\(ms) ms · no target"
        }
        let kind = String(describing: target.kind)
        let detail = target.kind == .other ? (target.identifier ?? "") : target.path
        return "\(ms) ms · \(kind) \(detail)"
    }

    // MARK: - 辅助

    static func configuration(from store: SettingsStore) -> HoverStateMachine.Configuration {
        func override(_ ms: Int) -> TimeInterval? {
            ms > 0 ? Double(ms) / 1000.0 : nil
        }
        return HoverStateMachine.Configuration(
            hoverDelay: Double(store.hoverDelayMs) / 1000.0,
            cooldown: 1.0,
            fileDelay: override(store.fileHoverDelayMs),
            folderDelay: override(store.folderHoverDelayMs),
            otherDelay: override(store.otherHoverDelayMs),
            safeModeExtraDelay: store.safeMode ? 0.3 : 0
        )
    }

    private static func uptime() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    private static func isExcluded(_ bundleID: String) -> Bool {
        bundleID == Bundle.main.bundleIdentifier || SettingsStore.excludedBundleIDs.contains(bundleID)
    }

    private func isLeftMouseButtonDown() -> Bool {
        leftMouseDownProvider()
    }
}
