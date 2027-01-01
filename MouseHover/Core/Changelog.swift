import Foundation

/// 版本更新日志：更新后首次打开显示版本号与简短 change log。
enum Changelog {
    struct Entry {
        let version: String
        let zh: String
        let en: String
    }

    static let storageKey = "lastChangelogVersion"

    static let entries: [Entry] = [
        Entry(
            version: "0.1.1",
            zh: "• 新增触发方式：快速左右滑动立即触发\n• Release 提供 Universal / arm64 / x86_64 三种包\n• README 重写为用户视角并新增一键安装命令\n• 修复整行识别、返回按钮连续后退与滑动竞态",
            en: "• New trigger mode: quick left-right swipe fires instantly\n• Releases ship Universal / arm64 / x86_64 builds\n• README rewritten for users with a one-line installer\n• Fixes: row detection, Back-button repeat, slide race"
        ),
        Entry(
            version: "0.1.0",
            zh: "• 新增全局启用/停用快捷键\n• 新增自动更新与版本检测\n• 支持窗口激活、按 App 动作规则、配置导入导出\n• 优化整行识别、返回按钮重复后退与悬停体验",
            en: "• Global enable/disable shortcut\n• Auto-update and version check\n• Window activation, per-app rules, config import/export\n• Better row detection, Back-button repeat, and hover feel"
        )
    ]

    static func entry(for version: String) -> Entry? {
        entries.first(where: { $0.version == version })
    }

    static func content(for version: String, language: AppLanguage) -> String {
        guard let entry = entry(for: version) else {
            return language.text(
                "• 问题修复与体验优化",
                "• Bug fixes and improvements"
            )
        }
        return language == .chinese ? entry.zh : entry.en
    }

    static func shouldShow(currentVersion: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: storageKey) != currentVersion
    }

    static func markShown(version: String, defaults: UserDefaults = .standard) {
        defaults.set(version, forKey: storageKey)
    }
}
