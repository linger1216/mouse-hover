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
    case doubleClick
    case rightClick

    func displayName(_ language: AppLanguage) -> String {
        switch self {
        case .doubleClick: return language.text("双击", "Double-click")
        case .rightClick: return language.text("右键", "Right-click")
        }
    }
}

enum MonitoredApp: String, CaseIterable, Codable {
    case finder = "com.apple.finder"

    var bundleIdentifier: String { rawValue }

    func displayName(_ language: AppLanguage) -> String {
        switch self {
        case .finder: return language.text("访达", "Finder")
        }
    }
}
