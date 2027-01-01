import Foundation

/// 纯逻辑的目标安全分类规则，便于单测。
enum TargetClassification {
    private static let secureRoles: Set<String> = ["AXSecureTextField"]
    private static let textInputRoles: Set<String> = ["AXTextField", "AXTextArea", "AXSearchField"]
    static let buttonRoles: Set<String> = [
        "AXButton", "AXPopUpButton", "AXMenuButton", "AXCheckBox", "AXRadioButton"
    ]

    static func isSecureRole(_ role: String, subrole: String) -> Bool {
        secureRoles.contains(role) || subrole == "AXSecureTextField"
    }

    static func isTextInputRole(_ role: String) -> Bool {
        textInputRoles.contains(role)
    }

    /// 是否应完全禁止触发（密码框、文本输入框）。
    /// Finder 文件名等带 file URL 的文本框已在前一步作为文件处理，不会进入此规则。
    static func shouldBlockWorkflow(role: String, subrole: String, hasFileURL: Bool, insideSecureField: Bool) -> Bool {
        if insideSecureField { return true }
        if hasFileURL { return false }
        if isSecureRole(role, subrole: subrole) { return true }
        if isTextInputRole(role) { return true }
        return false
    }
}
