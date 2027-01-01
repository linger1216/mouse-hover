import AppKit
import Foundation

extension Notification.Name {
    static let mouseHoverDidFire = Notification.Name("MouseHoverDidFire")
}

/// 触发反馈：轻量提示音；菜单栏图标闪烁由 StatusItemController 监听通知完成。
final class FeedbackService {
    static let shared = FeedbackService()

    private let sound: NSSound?

    init(soundName: String = "Tink") {
        self.sound = NSSound(named: NSSound.Name(soundName))
    }

    func play() {
        sound?.volume = 0.4
        sound?.stop()
        sound?.play()
    }
}
