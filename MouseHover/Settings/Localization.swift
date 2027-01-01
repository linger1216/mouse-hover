import Foundation

enum AppLanguage: String, CaseIterable, Codable {
    case chinese = "zh-Hans"
    case english = "en"

    func text(_ zh: String, _ en: String) -> String {
        self == .chinese ? zh : en
    }

    var displayName: String {
        switch self {
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }
}

enum TriggerAction: String, CaseIterable, Codable {
    case singleClick
    case doubleClick
    case rightClick

    func displayName(_ language: AppLanguage) -> String {
        switch self {
        case .singleClick: return language.text("单击", "Single-click")
        case .doubleClick: return language.text("双击", "Double-click")
        case .rightClick: return language.text("右键", "Right-click")
        }
    }
}

/// 按 App 覆盖动作规则。
enum AppActionOverride: String, CaseIterable, Codable {
    case inherit
    case disabled
    case singleClick
    case doubleClick
    case rightClick

    func displayName(_ language: AppLanguage) -> String {
        switch self {
        case .inherit: return language.text("跟随全局", "Use global")
        case .disabled: return language.text("不触发", "Disabled")
        case .singleClick: return language.text("单击", "Single-click")
        case .doubleClick: return language.text("双击", "Double-click")
        case .rightClick: return language.text("右键", "Right-click")
        }
    }
}

/// 触发方式：停留触发 / 快速左右滑动触发 / 两者皆可。
enum HoverTriggerMode: String, CaseIterable, Codable {
    case dwell
    case flick
    case both

    func displayName(_ language: AppLanguage) -> String {
        switch self {
        case .dwell: return language.text("停留", "Dwell")
        case .flick: return language.text("快速左右滑动", "Quick swipe")
        case .both: return language.text("停留或滑动", "Dwell or swipe")
        }
    }
}
