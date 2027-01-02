import AppKit
import QuartzCore

extension Notification.Name {
    static let mouseHoverDidFire = Notification.Name("MouseHoverDidFire")
}

/// 触发瞬间在鼠标位置显示短暂的涟漪动画（不改变菜单栏图标）。
final class CursorFeedback {
    static let shared = CursorFeedback()

    private var windows: [NSWindow] = []
    private let rippleDuration: CFTimeInterval = 0.42
    private let canvasSize: CGFloat = 64

    /// 把 CGEvent 屏幕坐标（主屏左上原点、y 向下）转为 AppKit 屏幕坐标（左下原点）。
    static func cocoaPoint(fromCG point: CGPoint, primaryScreenHeight: CGFloat? = nil) -> CGPoint {
        let height = primaryScreenHeight ?? NSScreen.screens.first?.frame.height ?? 0
        return CGPoint(x: point.x, y: height - point.y)
    }

    func show(at cgPoint: CGPoint) {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in
                self?.show(at: cgPoint)
            }
            return
        }
        let size = canvasSize
        let center = Self.cocoaPoint(fromCG: cgPoint)
        let rect = NSRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)

        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        window.setFrame(rect, display: false)

        let host = NSView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        window.contentView = host

        let accent = NSColor.controlAccentColor.cgColor

        // 中心小圆点
        let dotSize: CGFloat = 9
        let dot = CAShapeLayer()
        dot.frame = CGRect(x: size / 2 - dotSize / 2, y: size / 2 - dotSize / 2, width: dotSize, height: dotSize)
        dot.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: dotSize, height: dotSize), transform: nil)
        dot.fillColor = accent
        host.layer?.addSublayer(dot)

        // 外圈扩散涟漪
        let ringSize: CGFloat = 30
        let ring = CAShapeLayer()
        ring.frame = CGRect(x: size / 2 - ringSize / 2, y: size / 2 - ringSize / 2, width: ringSize, height: ringSize)
        ring.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: ringSize, height: ringSize), transform: nil)
        ring.fillColor = NSColor.clear.cgColor
        ring.strokeColor = accent
        ring.lineWidth = 2.5
        ring.opacity = 0
        host.layer?.addSublayer(ring)

        window.orderFrontRegardless()

        let duration = rippleDuration
        let easing = CAMediaTimingFunction(name: .easeOut)
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.55
        scale.toValue = 1.9
        scale.duration = duration
        scale.timingFunction = easing
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.95
        fade.toValue = 0.0
        fade.duration = duration
        fade.timingFunction = easing
        ring.add(scale, forKey: "ripple-scale")
        ring.add(fade, forKey: "ripple-fade")

        let dotFade = CABasicAnimation(keyPath: "opacity")
        dotFade.fromValue = 1.0
        dotFade.toValue = 0.0
        dotFade.duration = duration * 0.9
        dotFade.timingFunction = easing
        dot.add(dotFade, forKey: "dot-fade")
        dot.opacity = 0

        windows.append(window)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { [weak self, weak window] in
            guard let self, let window else { return }
            window.orderOut(nil)
            self.windows.removeAll { $0 === window }
        }
    }
}
