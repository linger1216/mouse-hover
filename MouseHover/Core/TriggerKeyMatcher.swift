import CoreGraphics
import Foundation

/// 受支持的修饰键集合（与 CGEventFlags 位一致，便于持久化与比较）。
struct ModifierSet: OptionSet, Hashable {
    let rawValue: UInt64

    static let shift = ModifierSet(rawValue: CGEventFlags.maskShift.rawValue)
    static let control = ModifierSet(rawValue: CGEventFlags.maskControl.rawValue)
    static let option = ModifierSet(rawValue: CGEventFlags.maskAlternate.rawValue)
    static let command = ModifierSet(rawValue: CGEventFlags.maskCommand.rawValue)

    static let supported: ModifierSet = [.shift, .control, .option, .command]

    /// 仅保留 MouseHover 支持的四个修饰键。
    init(flags: CGEventFlags) {
        self = ModifierSet(rawValue: flags.rawValue).intersection(.supported)
    }

    init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    private static let displayEntries: [(ModifierSet, String, String)] = [
        (.control, "⌃", "Control"),
        (.option, "⌥", "Option"),
        (.shift, "⇧", "Shift"),
        (.command, "⌘", "Command")
    ]

    /// 形如 "⌥⌘"（仅符号）。
    var symbolLabel: String {
        Self.displayEntries.filter { contains($0.0) }.map(\.1).joined()
    }

    /// 形如 "⌥⌘ Option+Command"，空集合返回 "无"。
    var displayLabel: String {
        if isEmpty { return "无" }
        let symbols = symbolLabel
        let names = Self.displayEntries.filter { contains($0.0) }.map(\.2).joined(separator: "+")
        return "\(symbols) \(names)"
    }
}

enum TriggerKeyMatcher {
    /// 配置的修饰键全部处于按下状态即匹配；空集合表示不需要按键。
    /// strict 为 true 时不允许多余修饰键（精确匹配）。
    static func isSatisfied(required: ModifierSet, flags: CGEventFlags, strict: Bool = false) -> Bool {
        if required.isEmpty { return true }
        return isSatisfied(required: required, modifierSet: ModifierSet(flags: flags), strict: strict)
    }

    /// 任意一个已配置修饰键松开即不匹配。
    static func isSatisfied(required: ModifierSet, modifierSet: ModifierSet, strict: Bool = false) -> Bool {
        if required.isEmpty { return true }
        return strict ? modifierSet == required : required.isSubset(of: modifierSet)
    }
}
