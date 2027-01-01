import CoreGraphics
import Foundation

/// 纯逻辑的“快速左右滑动”手势检测：在短时间内连续 3 次交替方向的水平移动，
/// 且整体保持在同一目标附近（垂直漂移和水平跨度受限）。
struct FlickDetector {
    struct Configuration: Equatable {
        var minSegment: CGFloat
        var window: TimeInterval
        var maxVerticalDrift: CGFloat
        var maxHorizontalSpan: CGFloat

        static let standard = Configuration(
            minSegment: 12,
            window: 0.7,
            maxVerticalDrift: 16,
            maxHorizontalSpan: 80
        )
        static let strict = Configuration(
            minSegment: 20,
            window: 0.42,
            maxVerticalDrift: 12,
            maxHorizontalSpan: 80
        )

        /// 无触发键模式下使用更严格的阈值，降低误触。
        static func resolve(noTriggerKey: Bool) -> Configuration {
            noTriggerKey ? .strict : .standard
        }
    }

    private struct Run {
        var sign: Int
        var distance: CGFloat
        var start: TimeInterval
    }

    /// 最近一次检测成功的手势包围盒（用于校验是否落在同一目标控件范围内）。
    private(set) var lastGestureBounds: CGRect?
    private var config: Configuration
    private var runs: [Run] = []
    private var lastX: CGFloat?
    private var lastY: CGFloat?
    /// 最近一段连续水平移动的垂直范围与水平范围（跨 3 段累计）。
    private var minY: CGFloat = 0
    private var maxY: CGFloat = 0
    private var minX: CGFloat = 0
    private var maxX: CGFloat = 0

    init(config: Configuration = .standard) {
        self.config = config
    }

    mutating func updateConfiguration(_ newConfig: Configuration) {
        guard newConfig != config else { return }
        config = newConfig
        reset()
    }

    mutating func reset() {
        lastGestureBounds = nil
        runs.removeAll()
        lastX = nil
        lastY = nil
        minY = 0
        maxY = 0
        minX = 0
        maxX = 0
    }

    var debugRunCount: Int { runs.count }

    mutating func add(x: CGFloat, y: CGFloat, time: TimeInterval) -> Bool {
        defer {
            lastX = x
            lastY = y
        }
        guard let lx = lastX, let ly = lastY else {
            runs.removeAll()
            return false
        }
        let dx = x - lx
        let dy = y - ly
        guard abs(dx) > 0.5 || abs(dy) > 0.5 else { return false }
        // 垂直分量过大：不是左右滑动，重置手势
        guard abs(dx) >= abs(dy) else {
            runs.removeAll()
            return false
        }
        let sign = dx > 0 ? 1 : -1
        if let last = runs.last, last.sign == sign {
            runs[runs.count - 1].distance += abs(dx)
        } else {
            runs.append(Run(sign: sign, distance: abs(dx), start: time))
        }
        if runs.count > 4 { runs.removeFirst() }
        guard runs.count == 1 else {
            minX = min(minX, x)
            maxX = max(maxX, x)
            minY = min(minY, y)
            maxY = max(maxY, y)
            return check(now: time)
        }
        minX = min(lx, x)
        maxX = max(lx, x)
        minY = min(ly, y)
        maxY = max(ly, y)
        return check(now: time)
    }

    private mutating func check(now: TimeInterval) -> Bool {
        guard runs.count >= 3 else { return false }
        let recent = Array(runs.suffix(3))
        guard recent[0].sign != recent[1].sign, recent[1].sign != recent[2].sign else { return false }
        guard recent.allSatisfy({ $0.distance >= config.minSegment }) else { return false }
        guard now - recent[0].start <= config.window else { return false }
        guard maxY - minY <= config.maxVerticalDrift else {
            reset()
            return false
        }
        guard maxX - minX <= config.maxHorizontalSpan else {
            reset()
            return false
        }
        lastGestureBounds = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        runs.removeAll()
        lastX = nil
        lastY = nil
        return true
    }
}
