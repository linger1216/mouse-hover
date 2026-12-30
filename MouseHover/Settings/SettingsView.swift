import AppKit
import UniformTypeIdentifiers

/// 设置窗口（纯 AppKit，无 SwiftUI 重框架依赖，支持中英文切换）。
final class SettingsViewController: NSViewController, NSTextFieldDelegate {
    private let store: SettingsStore
    private let onPermissionRefresh: () -> Void

    private let presetDelays = [200, 300, 500, 800]
    private let modifierOptions: [(set: ModifierSet, title: String)] = [
        ([.option], "⌥ Option"),
        ([.command], "⌘ Command"),
        ([.control], "⌃ Control"),
        ([.shift], "⇧ Shift")
    ]

    private var contentStack: NSStackView!

    private var enabledCheckbox: NSButton!
    private var languagePopup: NSPopUpButton!
    private var noTriggerCheckbox: NSButton!
    private var modifierCheckboxes: [(set: ModifierSet, button: NSButton)] = []
    private var triggerSummaryLabel: NSTextField!
    private var triggerWarningLabel: NSTextField!

    private var delayPopup: NSPopUpButton!
    private var customDelayRow: NSStackView!
    private var customDelayField: NSTextField!
    private var customDelayErrorLabel: NSTextField!
    private var repeatIntervalField: NSTextField!
    private var repeatIntervalErrorLabel: NSTextField!

    private var fileActionPopup: NSPopUpButton!
    private var folderActionPopup: NSPopUpButton!
    private var otherActionPopup: NSPopUpButton!
    private var effectiveAppsStack: NSStackView!
    private var effectiveAppsEmptyWarning: NSTextField!
    private var openFilesCheckbox: NSButton!
    private var openFoldersCheckbox: NSButton!
    private var openOtherCheckbox: NSButton!
    private var activateWindowCheckbox: NSButton!
    private var extensionsField: NSTextField!

    private var launchCheckbox: NSButton!
    private var launchErrorLabel: NSTextField!

    private var permissionStatusLabel: NSTextField!

    init(store: SettingsStore, onPermissionRefresh: @escaping () -> Void) {
        self.store = store
        self.onPermissionRefresh = onPermissionRefresh
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var lang: AppLanguage { store.language }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 700))
        rebuildContent()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        refreshAll()
    }

    // MARK: - 界面构建

    private func rebuildContent() {
        view.subviews.forEach { $0.removeFromSuperview() }
        modifierCheckboxes = []

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 7
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -18),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            document.heightAnchor.constraint(greaterThanOrEqualTo: scroll.contentView.heightAnchor)
        ])
        contentStack = stack

        buildSections(into: stack)
        refreshAll()
    }

    private func buildSections(into stack: NSStackView) {
        // 常规：启用 + 语言
        enabledCheckbox = checkbox(lang.text("启用 MouseHover", "Enable MouseHover"), action: #selector(enabledChanged))
        languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        languagePopup.addItems(withTitles: AppLanguage.allCases.map(\.displayName))
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged)
        addSection(to: stack, title: lang.text("常规", "General"), views: [
            enabledCheckbox,
            row([NSTextField(labelWithString: lang.text("语言", "Language")), languagePopup])
        ])

        // 触发键
        noTriggerCheckbox = checkbox(
            lang.text("不使用触发键（悬停即触发）", "No trigger key (trigger on hover)"),
            action: #selector(noTriggerChanged)
        )
        var triggerViews: [NSView] = [noTriggerCheckbox]
        for (index, option) in modifierOptions.enumerated() {
            let box = checkbox(option.title, action: #selector(modifierChanged(_:)))
            box.tag = index
            modifierCheckboxes.append((option.set, box))
            triggerViews.append(box)
        }
        triggerSummaryLabel = captionLabel("")
        triggerWarningLabel = captionLabel("", color: .systemOrange)
        triggerViews.append(triggerSummaryLabel)
        triggerViews.append(triggerWarningLabel)
        addSection(to: stack, title: lang.text("触发键", "Trigger Key"), views: triggerViews)

        // 悬停时间
        delayPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        delayPopup.addItems(withTitles: presetDelays.map { "\($0) ms" } + [lang.text("自定义…", "Custom…")])
        delayPopup.target = self
        delayPopup.action = #selector(delayPopupChanged)
        customDelayField = NSTextField(string: "\(store.hoverDelayMs)")
        customDelayField.widthAnchor.constraint(equalToConstant: 90).isActive = true
        customDelayField.delegate = self
        let msLabel = NSTextField(labelWithString: "ms")
        customDelayRow = row([customDelayField, msLabel])
        customDelayErrorLabel = captionLabel(
            lang.text("请输入 100–2000 之间的整数毫秒", "Enter an integer between 100 and 2000 ms"),
            color: .systemOrange
        )
        repeatIntervalField = NSTextField(string: "\(store.autoRepeatIntervalMs)")
        repeatIntervalField.widthAnchor.constraint(equalToConstant: 90).isActive = true
        repeatIntervalField.delegate = self
        repeatIntervalErrorLabel = captionLabel(
            lang.text("请输入 200–5000 之间的整数毫秒", "Enter an integer between 200 and 5000 ms"),
            color: .systemOrange
        )
        let repeatHint = captionLabel(lang.text(
            "自动重复间隔：停在 Finder 返回/前进按钮保持不动时，每隔多久重复点击一次（200–5000 ms，默认 1000 ms）。",
            "Auto-repeat interval: how often to click again while resting on Finder Back/Forward buttons (200–5000 ms, default 1000 ms)."
        ))
        let delayHint = captionLabel(lang.text(
            "预置 200 / 300 / 500 / 800 ms，自定义范围 100–2000 ms。无触发键模式建议 ≥ 500 ms。",
            "Presets: 200 / 300 / 500 / 800 ms; custom range 100–2000 ms. Without a trigger key, 500 ms or more is recommended."
        ))
        addSection(to: stack, title: lang.text("悬停时间", "Hover Delay"), views: [
            row([NSTextField(labelWithString: lang.text("悬停时间", "Hover delay")), delayPopup]),
            customDelayRow,
            customDelayErrorLabel,
            delayHint,
            row([NSTextField(labelWithString: lang.text("自动重复间隔", "Auto-repeat interval")), repeatIntervalField, NSTextField(labelWithString: "ms")]),
            repeatIntervalErrorLabel,
            repeatHint
        ])

        // 生效 App（多选）
        effectiveAppsStack = NSStackView()
        effectiveAppsStack.orientation = .vertical
        effectiveAppsStack.alignment = .leading
        effectiveAppsStack.spacing = 4
        effectiveAppsStack.translatesAutoresizingMaskIntoConstraints = false
        effectiveAppsStack.widthAnchor.constraint(equalToConstant: 540).isActive = true
        effectiveAppsEmptyWarning = captionLabel(
            lang.text("未选择任何 App，MouseHover 不会触发。", "No apps selected; MouseHover will not trigger."),
            color: .systemOrange
        )
        let addAppButton = NSButton(
            title: lang.text("添加 App…", "Add App…"),
            target: self,
            action: #selector(addApps)
        )
        let addRunningAppButton = NSButton(
            title: lang.text("添加运行中的 App…", "Add Running App…"),
            target: self,
            action: #selector(showRunningAppsMenu(_:))
        )
        let appHint = captionLabel(lang.text(
            "仅当前台 App 在生效列表中时触发；可多选 App（默认仅访达）。未选择任何 App 时不触发。",
            "Triggers only when the frontmost app is in this list; multiple apps are supported (Finder by default). No apps selected means no triggers."
        ))
        addSection(to: stack, title: lang.text("生效 App", "Effective Apps"), views: [
            effectiveAppsStack,
            effectiveAppsEmptyWarning,
            row([addAppButton, addRunningAppButton]),
            appHint
        ])

        // 打开目标（复选框 + 各自动作）
        openFilesCheckbox = checkbox(lang.text("文件", "Files"), action: #selector(targetOptionChanged))
        fileActionPopup = makeActionPopup(#selector(fileActionChanged))
        openFoldersCheckbox = checkbox(lang.text("文件夹", "Folders"), action: #selector(targetOptionChanged))
        folderActionPopup = makeActionPopup(#selector(folderActionChanged))
        openOtherCheckbox = checkbox(
            lang.text("其他界面元素（按钮、链接、边栏、路径栏等）", "Other UI elements (buttons, links, sidebar, path bar, etc.)"),
            action: #selector(targetOptionChanged)
        )
        otherActionPopup = makeActionPopup(#selector(otherActionChanged))
        extensionsField = NSTextField()
        extensionsField.placeholderString = lang.text(
            "如 pdf, docx, xlsx（留空表示所有文件）",
            "e.g. pdf, docx, xlsx (empty = all files)"
        )
        extensionsField.widthAnchor.constraint(equalToConstant: 500).isActive = true
        extensionsField.delegate = self
        let targetHint = captionLabel(lang.text(
            "每个目标可单独勾选并设置动作（单击 / 双击 / 右键）。任意位置均可触发：检测到文件/文件夹时按其动作执行，其他界面元素按其动作执行。MouseHover 本身与设置页面不会触发。",
            "Each target can be enabled and assigned its own action (single-click / double-click / right-click). Anywhere can trigger: files/folders use their action, other UI elements use their action. MouseHover itself and its settings window never trigger."
        ))
        let extensionHint = captionLabel(lang.text(
            "文件后缀过滤仅对文件生效；逗号或空格分隔，大小写与点号不敏感；留空表示所有文件。",
            "File extension filter applies to files only; separate with commas or spaces; case and leading dots are ignored; empty means all files."
        ))
        addSection(to: stack, title: lang.text("打开目标", "Open Target"), views: [
            row([openFilesCheckbox, fileActionPopup]),
            extensionsField,
            row([openFoldersCheckbox, folderActionPopup]),
            row([openOtherCheckbox, otherActionPopup]),
            targetHint,
            extensionHint
        ])

        // 窗口激活
        activateWindowCheckbox = checkbox(
            lang.text("悬停激活未激活窗口", "Activate inactive window on hover"),
            action: #selector(activateWindowChanged)
        )
        let activateHint = captionLabel(lang.text(
            "开启后，鼠标悬停在生效 App 的未激活窗口上达到悬停时间，会将该窗口激活到前台（不执行单击/双击）；仍遵守触发键、滑动暂停与悬停延迟。",
            "When enabled, resting on an inactive window of an effective app for the hover delay brings it to the front (no click is sent); trigger key, slide pause, and hover delay still apply."
        ))
        addSection(to: stack, title: lang.text("窗口激活", "Window Activation"), views: [
            activateWindowCheckbox,
            activateHint
        ])

        // 开机启动
        launchCheckbox = checkbox(lang.text("登录时自动启动", "Launch at login"), action: #selector(launchAtLoginChanged))
        launchErrorLabel = captionLabel("", color: .systemRed)
        addSection(to: stack, title: lang.text("开机启动", "Launch at Login"), views: [launchCheckbox, launchErrorLabel])

        // 辅助功能权限
        permissionStatusLabel = NSTextField(labelWithString: "")
        let permissionHint = captionLabel(lang.text(
            "MouseHover 需要辅助功能权限来读取 Finder 元素和监听全局鼠标事件。授权后请点击“重新检测”。",
            "MouseHover needs Accessibility permission to read Finder elements and listen to global mouse events. After granting it, click “Recheck”."
        ))
        let openSettingsButton = NSButton(
            title: lang.text("打开系统设置", "Open System Settings"),
            target: self,
            action: #selector(openAccessibilitySettings)
        )
        let recheckButton = NSButton(title: lang.text("重新检测", "Recheck"), target: self, action: #selector(recheckPermission))
        addSection(to: stack, title: lang.text("辅助功能权限", "Accessibility Permission"), views: [
            permissionStatusLabel,
            permissionHint,
            row([openSettingsButton, recheckButton])
        ])
    }

    private func addSection(to stack: NSStackView, title: String, views: [NSView]) {
        if !stack.arrangedSubviews.isEmpty {
            let spacer = NSView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.heightAnchor.constraint(equalToConstant: 4).isActive = true
            stack.addArrangedSubview(spacer)
        }
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(titleLabel)
        views.forEach { stack.addArrangedSubview($0) }
    }

    private func checkbox(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: self, action: action)
        button.controlSize = .regular
        return button
    }

    private func makeActionPopup(_ action: Selector) -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.addItems(withTitles: TriggerAction.allCases.map { $0.displayName(lang) })
        popup.target = self
        popup.action = action
        return popup
    }

    private func captionLabel(_ text: String, color: NSColor = .secondaryLabelColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = color
        label.preferredMaxLayoutWidth = 540
        return label
    }

    private func row(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = spacing
        return row
    }

    // MARK: - 状态刷新

    private func refreshAll() {
        refreshLanguageUI()
        refreshTriggerUI()
        refreshDelayUI()
        refreshEffectiveAppsUI()
        refreshTargetUI()
        refreshLaunchUI()
        refreshPermissionUI()
        extensionsField.stringValue = store.fileExtensions.joined(separator: ", ")
        customDelayField.stringValue = "\(store.hoverDelayMs)"
        repeatIntervalField.stringValue = "\(store.autoRepeatIntervalMs)"
    }

    private func refreshLanguageUI() {
        if let index = AppLanguage.allCases.firstIndex(of: store.language) {
            languagePopup.selectItem(at: index)
        }
    }

    private func refreshTriggerUI() {
        enabledCheckbox.state = store.enabled ? .on : .off
        let noTrigger = store.triggerModifiers.isEmpty
        noTriggerCheckbox.state = noTrigger ? .on : .off
        for (modifier, button) in modifierCheckboxes {
            button.state = store.triggerModifiers.contains(modifier) ? .on : .off
            button.isEnabled = !noTrigger
        }
        let label = store.triggerModifiers.isEmpty ? lang.text("无", "None") : store.triggerModifiers.displayLabel
        triggerSummaryLabel.stringValue = lang.text("当前：\(label)", "Current: \(label)")
        triggerWarningLabel.isHidden = !noTrigger
        if noTrigger {
            var warning = lang.text(
                "未设置触发键：鼠标在 Finder 文件/文件夹上悬停达到延迟就会触发，容易误触。",
                "No trigger key: hovering over a Finder item for the delay will trigger automatically, which is easy to trigger by accident."
            )
            if store.hoverDelayMs < 300 {
                warning += "\n" + lang.text(
                    "无触发键且延迟低于 300 ms，建议使用 500 ms 或以上。",
                    "Without a trigger key and with a delay under 300 ms, 500 ms or more is recommended."
                )
            }
            triggerWarningLabel.stringValue = warning
        }
    }

    private func refreshDelayUI() {
        let isPreset = presetDelays.contains(store.hoverDelayMs)
        if let index = presetDelays.firstIndex(of: store.hoverDelayMs) {
            delayPopup.selectItem(at: index)
        } else {
            delayPopup.selectItem(at: presetDelays.count)
        }
        customDelayRow.isHidden = isPreset
        customDelayErrorLabel.isHidden = true
        customDelayField.stringValue = "\(store.hoverDelayMs)"
        repeatIntervalField.stringValue = "\(store.autoRepeatIntervalMs)"
        repeatIntervalErrorLabel.isHidden = true
    }

    private func refreshEffectiveAppsUI() {
        effectiveAppsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, bundleID) in store.effectiveBundleIDs.enumerated() {
            let rowView = makeAppRow(bundleID: bundleID, index: index)
            effectiveAppsStack.addArrangedSubview(rowView)
            rowView.widthAnchor.constraint(equalTo: effectiveAppsStack.widthAnchor).isActive = true
        }
        effectiveAppsEmptyWarning.isHidden = !store.effectiveBundleIDs.isEmpty
    }

    private func makeAppRow(bundleID: String, index: Int) -> NSView {
        let appURL = Self.applicationURL(forBundleID: bundleID)
        let icon = NSImageView()
        if let appURL {
            icon.image = NSWorkspace.shared.icon(forFile: appURL.path)
        } else {
            icon.image = NSImage(named: NSImage.applicationIconName)
        }
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 22).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 22).isActive = true

        let name = Self.applicationName(forBundleID: bundleID, url: appURL) ?? bundleID
        let nameLabel = NSTextField(labelWithString: name)
        nameLabel.font = .systemFont(ofSize: 12, weight: .medium)
        nameLabel.lineBreakMode = .byTruncatingTail
        let idLabel = NSTextField(labelWithString: bundleID)
        idLabel.font = .systemFont(ofSize: 10)
        idLabel.textColor = .secondaryLabelColor
        idLabel.lineBreakMode = .byTruncatingMiddle

        let labels = NSStackView(views: [nameLabel, idLabel])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 1

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)

        let removeButton = NSButton(
            title: lang.text("移除", "Remove"),
            target: self,
            action: #selector(removeEffectiveApp(_:))
        )
        removeButton.bezelStyle = .rounded
        removeButton.controlSize = .small
        removeButton.tag = index

        let rowView = NSStackView(views: [icon, labels, spacer, removeButton])
        rowView.orientation = .horizontal
        rowView.alignment = .centerY
        rowView.spacing = 8
        return rowView
    }

    private static var excludedBundleIDs: Set<String> {
        var ids: Set<String> = ["com.apple.loginwindow", "com.mousehover.app"]
        if let selfID = Bundle.main.bundleIdentifier {
            ids.insert(selfID)
        }
        return ids
    }

    private static func applicationURL(forBundleID bundleID: String) -> URL? {
        if bundleID == "com.apple.finder" {
            return URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    private static func applicationName(forBundleID bundleID: String, url: URL?) -> String? {
        guard let url, let bundle = Bundle(url: url) else { return nil }
        return (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? bundleID
    }

    private func refreshTargetUI() {
        openFilesCheckbox.state = store.openFiles ? .on : .off
        openFoldersCheckbox.state = store.openFolders ? .on : .off
        openOtherCheckbox.state = store.openOtherElements ? .on : .off
        activateWindowCheckbox.state = store.activateInactiveWindow ? .on : .off
        extensionsField.isEnabled = store.openFiles
        fileActionPopup.isEnabled = store.openFiles
        folderActionPopup.isEnabled = store.openFolders
        otherActionPopup.isEnabled = store.openOtherElements
        selectAction(store.fileAction, in: fileActionPopup)
        selectAction(store.folderAction, in: folderActionPopup)
        selectAction(store.otherAction, in: otherActionPopup)
    }

    private func selectAction(_ action: TriggerAction, in popup: NSPopUpButton) {
        if let index = TriggerAction.allCases.firstIndex(of: action) {
            popup.selectItem(at: index)
        }
    }

    private func selectedAction(from popup: NSPopUpButton) -> TriggerAction? {
        let index = popup.indexOfSelectedItem
        guard TriggerAction.allCases.indices.contains(index) else { return nil }
        return TriggerAction.allCases[index]
    }

    private func refreshLaunchUI() {
        launchCheckbox.state = store.launchAtLogin ? .on : .off
        if let error = store.launchAtLoginError {
            launchErrorLabel.stringValue = error
            launchErrorLabel.textColor = .systemRed
            launchErrorLabel.isHidden = false
        } else if LaunchAtLoginService.requiresApproval {
            launchErrorLabel.stringValue = lang.text(
                "已注册，需要在 系统设置 → 通用 → 登录项 中允许。",
                "Registered, but needs approval in System Settings → General → Login Items."
            )
            launchErrorLabel.textColor = .systemOrange
            launchErrorLabel.isHidden = false
        } else {
            launchErrorLabel.isHidden = true
        }
    }

    private func refreshPermissionUI() {
        let granted = PermissionService.isTrusted
        permissionStatusLabel.stringValue = granted
            ? lang.text("辅助功能权限：已授予", "Accessibility permission: granted")
            : lang.text("辅助功能权限：未授予", "Accessibility permission: not granted")
        permissionStatusLabel.textColor = granted ? .systemGreen : .systemOrange
    }

    // MARK: - Actions

    @objc private func enabledChanged() {
        store.enabled = enabledCheckbox.state == .on
        refreshTriggerUI()
    }

    @objc private func languageChanged() {
        let index = languagePopup.indexOfSelectedItem
        guard AppLanguage.allCases.indices.contains(index) else { return }
        let selected = AppLanguage.allCases[index]
        guard selected != store.language else { return }
        store.language = selected
        rebuildContent()
        view.window?.title = selected.text("MouseHover 设置", "MouseHover Settings")
        view.window?.makeFirstResponder(nil)
    }

    @objc private func noTriggerChanged() {
        if noTriggerCheckbox.state == .on {
            store.triggerModifiers = []
        } else if store.triggerModifiers.isEmpty {
            store.triggerModifiers = [.option]
        }
        refreshTriggerUI()
    }

    @objc private func modifierChanged(_ sender: NSButton) {
        guard modifierOptions.indices.contains(sender.tag) else { return }
        let modifier = modifierOptions[sender.tag].set
        if sender.state == .on {
            store.triggerModifiers.insert(modifier)
        } else {
            store.triggerModifiers.remove(modifier)
        }
        refreshTriggerUI()
    }

    @objc private func delayPopupChanged() {
        let index = delayPopup.indexOfSelectedItem
        if presetDelays.indices.contains(index) {
            store.hoverDelayMs = presetDelays[index]
            refreshDelayUI()
            refreshTriggerUI()
        } else {
            customDelayField.stringValue = "\(store.hoverDelayMs)"
            customDelayRow.isHidden = false
            customDelayErrorLabel.isHidden = true
            view.window?.makeFirstResponder(customDelayField)
        }
    }

    @objc private func fileActionChanged() {
        guard let action = selectedAction(from: fileActionPopup) else { return }
        store.fileAction = action
    }

    @objc private func folderActionChanged() {
        guard let action = selectedAction(from: folderActionPopup) else { return }
        store.folderAction = action
    }

    @objc private func otherActionChanged() {
        guard let action = selectedAction(from: otherActionPopup) else { return }
        store.otherAction = action
    }

    @objc private func addApps() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.applicationBundle]
        panel.message = lang.text("选择要生效的 App（可多选）", "Choose apps where MouseHover is active (multiple selection)")
        guard panel.runModal() == .OK else { return }
        addBundleIDs(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
    }

    @objc private func showRunningAppsMenu(_ sender: NSButton) {
        let menu = NSMenu()
        let excluded = Self.excludedBundleIDs.union(store.effectiveBundleIDs)
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> (String, String)? in
                guard let id = app.bundleIdentifier, !excluded.contains(id) else { return nil }
                return (id, app.localizedName ?? id)
            }
            .sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }

        if apps.isEmpty {
            let item = NSMenuItem(
                title: lang.text("没有可添加的运行中 App", "No running apps to add"),
                action: nil,
                keyEquivalent: ""
            )
            item.isEnabled = false
            menu.addItem(item)
        } else {
            for (id, name) in apps {
                let item = NSMenuItem(title: name, action: #selector(addRunningAppChosen(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = id
                menu.addItem(item)
            }
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func addRunningAppChosen(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        addBundleIDs([id])
    }

    private func addBundleIDs(_ ids: [String]) {
        var updated = store.effectiveBundleIDs
        let excluded = Self.excludedBundleIDs
        for id in ids where !id.isEmpty && !excluded.contains(id) && !updated.contains(id) {
            updated.append(id)
        }
        if updated != store.effectiveBundleIDs {
            store.effectiveBundleIDs = updated
        }
        refreshEffectiveAppsUI()
    }

    @objc private func removeEffectiveApp(_ sender: NSButton) {
        guard store.effectiveBundleIDs.indices.contains(sender.tag) else { return }
        var updated = store.effectiveBundleIDs
        updated.remove(at: sender.tag)
        store.effectiveBundleIDs = updated
        refreshEffectiveAppsUI()
    }

    @objc private func activateWindowChanged() {
        store.activateInactiveWindow = activateWindowCheckbox.state == .on
        refreshTargetUI()
    }

    @objc private func targetOptionChanged() {
        store.openFiles = openFilesCheckbox.state == .on
        store.openFolders = openFoldersCheckbox.state == .on
        store.openOtherElements = openOtherCheckbox.state == .on
        refreshTargetUI()
    }

    @objc private func launchAtLoginChanged() {
        let enabled = launchCheckbox.state == .on
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            store.launchAtLogin = enabled
            store.launchAtLoginError = (enabled && LaunchAtLoginService.requiresApproval)
                ? lang.text(
                    "已注册，需要在 系统设置 → 通用 → 登录项 中允许。",
                    "Registered, but needs approval in System Settings → General → Login Items."
                )
                : nil
        } catch {
            store.launchAtLogin = LaunchAtLoginService.isEnabled
            store.launchAtLoginError = lang.text(
                "开机启动设置失败：\(error.localizedDescription)",
                "Failed to update launch at login: \(error.localizedDescription)"
            )
        }
        refreshLaunchUI()
    }

    @objc private func openAccessibilitySettings() {
        PermissionService.openAccessibilitySettings()
    }

    @objc private func recheckPermission() {
        refreshPermissionUI()
        onPermissionRefresh()
    }


    // MARK: - NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSTextField else { return }
        if field === customDelayField {
            let text = customDelayField.stringValue.trimmingCharacters(in: .whitespaces)
            if let value = Int(text),
               value >= SettingsStore.minHoverDelayMs,
               value <= SettingsStore.maxHoverDelayMs
            {
                customDelayErrorLabel.isHidden = true
                store.hoverDelayMs = value
                refreshTriggerUI()
            } else {
                customDelayErrorLabel.isHidden = false
            }
        } else if field === repeatIntervalField {
            let text = repeatIntervalField.stringValue.trimmingCharacters(in: .whitespaces)
            if let value = Int(text),
               value >= SettingsStore.minAutoRepeatIntervalMs,
               value <= SettingsStore.maxAutoRepeatIntervalMs
            {
                repeatIntervalErrorLabel.isHidden = true
                store.autoRepeatIntervalMs = value
            } else {
                repeatIntervalErrorLabel.isHidden = false
            }
        } else if field === extensionsField {
            store.fileExtensions = OpenTargetFilter.parseExtensions(from: extensionsField.stringValue)
        }
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
