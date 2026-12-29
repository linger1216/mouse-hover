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

    private var actionPopup: NSPopUpButton!
    private var effectiveAppsStack: NSStackView!
    private var effectiveAppsEmptyWarning: NSTextField!
    private var openFilesCheckbox: NSButton!
    private var openFoldersCheckbox: NSButton!
    private var openOtherCheckbox: NSButton!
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
        let delayHint = captionLabel(lang.text(
            "预置 200 / 300 / 500 / 800 ms，自定义范围 100–2000 ms。无触发键模式建议 ≥ 500 ms。",
            "Presets: 200 / 300 / 500 / 800 ms; custom range 100–2000 ms. Without a trigger key, 500 ms or more is recommended."
        ))
        addSection(to: stack, title: lang.text("悬停时间", "Hover Delay"), views: [
            row([NSTextField(labelWithString: lang.text("悬停时间", "Hover delay")), delayPopup]),
            customDelayRow,
            customDelayErrorLabel,
            delayHint
        ])

        // 触发动作
        actionPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        actionPopup.addItems(withTitles: TriggerAction.allCases.map { $0.displayName(lang) })
        actionPopup.target = self
        actionPopup.action = #selector(triggerActionChanged)
        let actionHint = captionLabel(lang.text(
            "双击模式：文件/文件夹执行双击（Finder 内容区文件用默认应用打开、文件夹在当前窗口进入；其他 App 发送合成双击）；其他界面元素执行单击。右键模式：所有目标发送合成右键。",
            "Double-click mode: files/folders get a double-click (Finder files open in the default app, Finder folders enter in the current window; other apps receive a synthetic double-click); other UI elements get a single click. Right-click mode: all targets receive a synthetic right-click."
        ))
        addSection(to: stack, title: lang.text("触发动作", "Trigger Action"), views: [
            row([NSTextField(labelWithString: lang.text("悬停后动作", "Action on trigger")), actionPopup]),
            actionHint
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

        // 打开目标（复选框）
        openFilesCheckbox = checkbox(lang.text("文件", "Files"), action: #selector(targetOptionChanged))
        openFoldersCheckbox = checkbox(lang.text("文件夹", "Folders"), action: #selector(targetOptionChanged))
        openOtherCheckbox = checkbox(
            lang.text("其他界面元素（按钮、链接、边栏、路径栏等）", "Other UI elements (buttons, links, sidebar, path bar, etc.)"),
            action: #selector(targetOptionChanged)
        )
        extensionsField = NSTextField()
        extensionsField.placeholderString = lang.text(
            "如 pdf, docx, xlsx（留空表示所有文件）",
            "e.g. pdf, docx, xlsx (empty = all files)"
        )
        extensionsField.widthAnchor.constraint(equalToConstant: 500).isActive = true
        extensionsField.delegate = self
        let targetHint = captionLabel(lang.text(
            "任何位置均可触发：检测为文件/文件夹时执行双击（Finder 内容区文件夹仍在当前窗口进入），其他界面元素执行单击；右键模式全部执行右键。",
            "Anywhere can trigger: detected files/folders get a double-click (Finder content folders still enter in the current window), other UI elements get a single click; right-click mode right-clicks everything."
        ))
        let extensionHint = captionLabel(lang.text(
            "文件后缀过滤仅对文件生效；逗号或空格分隔，大小写与点号不敏感；留空表示所有文件。",
            "File extension filter applies to files only; separate with commas or spaces; case and leading dots are ignored; empty means all files."
        ))
        addSection(to: stack, title: lang.text("打开目标", "Open Target"), views: [
            openFilesCheckbox,
            extensionsField,
            openFoldersCheckbox,
            openOtherCheckbox,
            targetHint,
            extensionHint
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
        let automationHint = captionLabel(lang.text(
            "双击文件夹在当前 Finder 窗口进入需要“自动化”权限控制 Finder：首次使用会弹窗请求，拒绝或无窗口时回退为新窗口打开。",
            "Entering folders in the current Finder window needs Automation permission to control Finder: macOS prompts on first use; if denied or no window exists, it falls back to a new window."
        ))
        let openSettingsButton = NSButton(
            title: lang.text("打开系统设置", "Open System Settings"),
            target: self,
            action: #selector(openAccessibilitySettings)
        )
        let recheckButton = NSButton(title: lang.text("重新检测", "Recheck"), target: self, action: #selector(recheckPermission))
        let automationButton = NSButton(
            title: lang.text("自动化设置", "Automation Settings"),
            target: self,
            action: #selector(openAutomationSettings)
        )
        addSection(to: stack, title: lang.text("辅助功能权限", "Accessibility Permission"), views: [
            permissionStatusLabel,
            permissionHint,
            automationHint,
            row([openSettingsButton, recheckButton, automationButton])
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
        refreshActionUI()
        refreshEffectiveAppsUI()
        refreshTargetUI()
        refreshLaunchUI()
        refreshPermissionUI()
        extensionsField.stringValue = store.fileExtensions.joined(separator: ", ")
        customDelayField.stringValue = "\(store.hoverDelayMs)"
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
    }

    private func refreshActionUI() {
        if let actionIndex = TriggerAction.allCases.firstIndex(of: store.triggerAction) {
            actionPopup.selectItem(at: actionIndex)
        }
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
        extensionsField.isEnabled = store.openFiles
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

    @objc private func triggerActionChanged() {
        let index = actionPopup.indexOfSelectedItem
        guard TriggerAction.allCases.indices.contains(index) else { return }
        store.triggerAction = TriggerAction.allCases[index]
        refreshActionUI()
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

    @objc private func openAutomationSettings() {
        PermissionService.openAutomationSettings()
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
        } else if field === extensionsField {
            store.fileExtensions = OpenTargetFilter.parseExtensions(from: extensionsField.stringValue)
        }
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
