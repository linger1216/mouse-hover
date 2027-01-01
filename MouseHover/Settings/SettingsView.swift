import AppKit
import UniformTypeIdentifiers

/// 设置窗口（纯 AppKit，支持中英文切换，分标签页）。
final class SettingsViewController: NSViewController, NSTextFieldDelegate, NSTabViewDelegate {
    private let store: SettingsStore
    private let onPermissionRefresh: () -> Void
    private let updateService: UpdateService

    private let presetDelays = [200, 300, 500, 800]
    private let modifierOptions: [(set: ModifierSet, title: String)] = [
        ([.option], "⌥ Option"),
        ([.command], "⌘ Command"),
        ([.control], "⌃ Control"),
        ([.shift], "⇧ Shift")
    ]

    private var tabView: NSTabView?
    private var selectedTabIndex = 0

    // 常规
    private var enabledCheckbox: NSButton!
    private var languagePopup: NSPopUpButton!
    private var noTriggerCheckbox: NSButton!
    private var modifierCheckboxes: [(set: ModifierSet, button: NSButton)] = []
    private var strictCheckbox: NSButton!
    private var triggerModePopup: NSPopUpButton!
    private var triggerSummaryLabel: NSTextField!
    private var triggerWarningLabel: NSTextField!
    private var hotkeyDisplayLabel: NSTextField!
    private var recordHotkeyButton: NSButton!
    private var clearHotkeyButton: NSButton!
    private var hotkeyErrorLabel: NSTextField!
    private var hotkeyMonitor: Any?
    private var windowCloseObserver: NSObjectProtocol?

    private var delayPopup: NSPopUpButton!
    private var customDelayRow: NSStackView!
    private var customDelayField: NSTextField!
    private var customDelayErrorLabel: NSTextField!
    private var repeatIntervalField: NSTextField!
    private var repeatIntervalErrorLabel: NSTextField!

    private var activateWindowCheckbox: NSButton!
    private var activateAnyAppCheckbox: NSButton!
    private var continueAfterActivationCheckbox: NSButton!

    private var launchCheckbox: NSButton!
    private var launchErrorLabel: NSTextField!
    private var permissionStatusLabel: NSTextField!

    // 目标与 App
    private var effectiveAllAppsCheckbox: NSButton!
    private var effectiveAppsStack: DropTargetStackView!
    private var effectiveAppsEmptyWarning: NSTextField!
    private var effectiveAppsAllWarning: NSTextField!
    private var chooseInstalledAppsButton: NSButton!
    private var addAppFilesButton: NSButton!
    private var addRunningAppButton: NSButton!

    private var openFilesCheckbox: NSButton!
    private var openFoldersCheckbox: NSButton!
    private var openOtherCheckbox: NSButton!
    private var fileActionPopup: NSPopUpButton!
    private var folderActionPopup: NSPopUpButton!
    private var otherActionPopup: NSPopUpButton!
    private var extensionsField: NSTextField!

    // 配置
    private var configStatusLabel: NSTextField!
    private var versionLabel: NSTextField!
    private var updateStatusLabel: NSTextField!
    private var checkUpdatesButton: NSButton!
    private var installUpdateButton: NSButton!

    init(
        store: SettingsStore,
        onPermissionRefresh: @escaping () -> Void,
        updateService: UpdateService = .shared
    ) {
        self.store = store
        self.onPermissionRefresh = onPermissionRefresh
        self.updateService = updateService
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var lang: AppLanguage { store.language }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 700))
        rebuildContent()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        refreshAll()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        if windowCloseObserver == nil, let window = view.window {
            windowCloseObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                self?.stopRecordingHotkey()
            }
        }
    }

    deinit {
        if let monitor = hotkeyMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let observer = windowCloseObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        store.isRecordingHotkey = false
    }

    // MARK: - 界面构建

    private func rebuildContent() {
        stopRecordingHotkey()
        view.subviews.forEach { $0.removeFromSuperview() }
        modifierCheckboxes = []

        let tabs = NSTabView()
        tabs.tabViewType = .topTabsBezelBorder
        tabs.delegate = self
        tabs.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabs)
        NSLayoutConstraint.activate([
            tabs.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            tabs.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            tabs.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            tabs.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8)
        ])
        tabView = tabs

        let generalStack = makeTab(title: lang.text("常规", "General"), id: "general")
        buildGeneralTab(into: generalStack)
        let targetsStack = makeTab(title: lang.text("目标与 App", "Targets & Apps"), id: "targets")
        buildTargetsTab(into: targetsStack)
        let configStack = makeTab(title: lang.text("配置", "Configuration"), id: "config")
        buildConfigTab(into: configStack)

        tabs.selectTabViewItem(at: min(max(selectedTabIndex, 0), tabs.numberOfTabViewItems - 1))
        refreshAll()
    }

    private func makeTab(title: String, id: String) -> NSStackView {
        let container = NSView()
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor)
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

        let item = NSTabViewItem(identifier: id)
        item.label = title
        item.view = container
        tabView?.addTabViewItem(item)
        return stack
    }

    // MARK: - 常规

    private func buildGeneralTab(into stack: NSStackView) {
        enabledCheckbox = checkbox(lang.text("启用 MouseHover", "Enable MouseHover"), action: #selector(enabledChanged))
        languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        languagePopup.addItems(withTitles: AppLanguage.allCases.map(\.displayName))
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged)
        addSection(to: stack, title: lang.text("常规", "General"), views: [
            enabledCheckbox,
            row([NSTextField(labelWithString: lang.text("语言", "Language")), languagePopup])
        ])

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
        strictCheckbox = checkbox(
            lang.text("严格匹配（不允许多余修饰键）", "Strict matching (no extra modifiers)"),
            action: #selector(strictModifiersChanged)
        )
        triggerSummaryLabel = captionLabel("")
        triggerWarningLabel = captionLabel("", color: .systemOrange)
        triggerViews.append(strictCheckbox)
        triggerViews.append(triggerSummaryLabel)
        triggerViews.append(triggerWarningLabel)
        addSection(to: stack, title: lang.text("触发键", "Trigger Key"), views: triggerViews)

        triggerModePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        triggerModePopup.addItems(withTitles: HoverTriggerMode.allCases.map { $0.displayName(lang) })
        triggerModePopup.target = self
        triggerModePopup.action = #selector(triggerModeChanged)
        let triggerModeHint = captionLabel(lang.text(
            "停留：停稳后触发；快速左右滑动：在目标上快速左右摆动立即触发。",
            "Dwell: fires after resting on the target; Quick swipe: fires immediately when you swipe left-right over it."
        ))
        addSection(to: stack, title: lang.text("触发方式", "Trigger Mode"), views: [
            row([NSTextField(labelWithString: lang.text("方式", "Mode")), triggerModePopup]),
            triggerModeHint
        ])

        hotkeyDisplayLabel = NSTextField(labelWithString: "")
        hotkeyDisplayLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        recordHotkeyButton = NSButton(title: lang.text("录制快捷键", "Record Shortcut"), target: self, action: #selector(toggleRecordHotkey))
        clearHotkeyButton = NSButton(title: lang.text("清除", "Clear"), target: self, action: #selector(clearHotkey))
        hotkeyErrorLabel = captionLabel("", color: .systemOrange)
        let hotkeyHint = captionLabel(lang.text(
            "全局启用/停用快捷键：按一次启用，再按一次停用（系统任意位置生效）；需至少一个修饰键（⌘ / ⌥ / ⌃ / ⇧）。录制时按 Esc 取消。",
            "Global enable/disable shortcut: press once to enable, again to disable (works anywhere); requires at least one modifier (⌘ / ⌥ / ⌃ / ⇧). Press Esc while recording to cancel."
        ))
        addSection(to: stack, title: lang.text("启用/停用快捷键", "Enable/Disable Shortcut"), views: [
            row([NSTextField(labelWithString: lang.text("当前快捷键", "Current shortcut")), hotkeyDisplayLabel, recordHotkeyButton, clearHotkeyButton]),
            hotkeyErrorLabel,
            hotkeyHint
        ])

        delayPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        delayPopup.addItems(withTitles: presetDelays.map { "\($0) ms" } + [lang.text("自定义…", "Custom…")])
        delayPopup.target = self
        delayPopup.action = #selector(delayPopupChanged)
        customDelayField = NSTextField(string: "\(store.hoverDelayMs)")
        customDelayField.widthAnchor.constraint(equalToConstant: 90).isActive = true
        customDelayField.delegate = self
        customDelayRow = row([customDelayField, NSTextField(labelWithString: "ms")])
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
        let delayHint = captionLabel(lang.text(
            "预置 200 / 300 / 500 / 800 ms，自定义范围 100–2000 ms。无触发键模式建议 ≥ 500 ms。",
            "Presets: 200 / 300 / 500 / 800 ms; custom range 100–2000 ms. Without a trigger key, 500 ms or more is recommended."
        ))
        let repeatHint = captionLabel(lang.text(
            "自动重复间隔：停在 Finder 返回/前进按钮保持不动时，每隔多久重复点击一次（200–5000 ms，默认 1000 ms）。",
            "Auto-repeat interval: how often to click again while resting on Finder Back/Forward buttons (200–5000 ms, default 1000 ms)."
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

        activateWindowCheckbox = checkbox(
            lang.text("悬停激活未激活窗口", "Activate inactive window on hover"),
            action: #selector(activateWindowChanged)
        )
        activateAnyAppCheckbox = checkbox(
            lang.text("允许激活任意 App 的未激活窗口（不受生效 App 限制）", "Activate inactive windows of any app (ignore Effective Apps)"),
            action: #selector(activateAnyAppChanged)
        )
        continueAfterActivationCheckbox = checkbox(
            lang.text("激活后继续执行该目标动作", "Continue with the target action after activation"),
            action: #selector(continueAfterActivationChanged)
        )
        let activateHint = captionLabel(lang.text(
            "开启后，鼠标悬停在未激活窗口上达到悬停时间会将其激活到前台；激活后 0.5 秒内不触发普通动作，避免误点。仍遵守触发键、滑动暂停与悬停延迟。",
            "When enabled, resting on an inactive window for the hover delay brings it to the front. Normal actions are suppressed for 0.5 s after activation to avoid accidental clicks. Trigger key, slide pause, and hover delay still apply."
        ))
        addSection(to: stack, title: lang.text("窗口激活", "Window Activation"), views: [
            activateWindowCheckbox,
            activateAnyAppCheckbox,
            continueAfterActivationCheckbox,
            activateHint
        ])

        launchCheckbox = checkbox(lang.text("登录时自动启动", "Launch at login"), action: #selector(launchAtLoginChanged))
        launchErrorLabel = captionLabel("", color: .systemRed)
        addSection(to: stack, title: lang.text("开机启动", "Launch at Login"), views: [launchCheckbox, launchErrorLabel])

        permissionStatusLabel = NSTextField(labelWithString: "")
        let permissionHint = captionLabel(lang.text(
            "MouseHover 需要辅助功能权限来读取界面元素和监听全局鼠标事件。授权后会自动重试，也可点击“重新检测”。",
            "MouseHover needs Accessibility permission to read UI elements and listen to global mouse events. It retries automatically after granting; you can also click “Recheck”."
        ))
        let openSettingsButton = NSButton(title: lang.text("打开系统设置", "Open System Settings"), target: self, action: #selector(openAccessibilitySettings))
        let recheckButton = NSButton(title: lang.text("重新检测", "Recheck"), target: self, action: #selector(recheckPermission))
        addSection(to: stack, title: lang.text("辅助功能权限", "Accessibility Permission"), views: [
            permissionStatusLabel,
            permissionHint,
            row([openSettingsButton, recheckButton])
        ])
    }

    // MARK: - 目标与 App

    private func buildTargetsTab(into stack: NSStackView) {
        // 生效 App（多选）
        effectiveAllAppsCheckbox = checkbox(
            lang.text("所有 App（不限制生效 App，MouseHover 自身除外）", "All apps (ignore Effective Apps; MouseHover excluded)"),
            action: #selector(effectiveAllAppsChanged)
        )
        effectiveAppsAllWarning = captionLabel(
            lang.text("当前对任意 App 生效，悬停会自动触发动作，请谨慎使用。", "Active in every app; hover will trigger actions automatically. Use with care."),
            color: .systemOrange
        )
        effectiveAppsStack = DropTargetStackView(frame: .zero)
        effectiveAppsStack.orientation = .vertical
        effectiveAppsStack.alignment = .leading
        effectiveAppsStack.spacing = 4
        effectiveAppsStack.translatesAutoresizingMaskIntoConstraints = false
        effectiveAppsStack.widthAnchor.constraint(equalToConstant: 560).isActive = true
        effectiveAppsStack.onDrop = { [weak self] urls in
            self?.addBundleIDs(urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
        }
        effectiveAppsEmptyWarning = captionLabel(
            lang.text("未选择任何 App，MouseHover 不会触发。", "No apps selected; MouseHover will not trigger."),
            color: .systemOrange
        )
        chooseInstalledAppsButton = NSButton(title: lang.text("选择已安装 App…", "Choose Installed Apps…"), target: self, action: #selector(presentInstalledAppsChooser))
        addAppFilesButton = NSButton(title: lang.text("添加 App…", "Add App…"), target: self, action: #selector(addApps))
        addRunningAppButton = NSButton(title: lang.text("添加运行中的 App…", "Add Running App…"), target: self, action: #selector(showRunningAppsMenu(_:)))
        let appHint = captionLabel(lang.text(
            "仅当前台 App 在生效列表中时触发；支持多选，也可把 .app 拖到列表中。默认仅访达。",
            "Triggers only when the frontmost app is in this list; multiple selection supported, and you can drag .app files onto the list. Finder by default."
        ))
        addSection(to: stack, title: lang.text("生效 App", "Effective Apps"), views: [
            effectiveAllAppsCheckbox,
            effectiveAppsAllWarning,
            effectiveAppsStack,
            effectiveAppsEmptyWarning,
            row([chooseInstalledAppsButton, addAppFilesButton, addRunningAppButton]),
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
        extensionsField.widthAnchor.constraint(equalToConstant: 520).isActive = true
        extensionsField.delegate = self
        let targetHint = captionLabel(lang.text(
            "每个目标可单独勾选并设置动作（单击 / 双击 / 右键）。任意位置均可触发；MouseHover 自身与设置页面不会触发。",
            "Each target can be enabled and assigned its own action (single-click / double-click / right-click). Anywhere can trigger; MouseHover itself and its settings window never trigger."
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
    }

    // MARK: - 配置

    private func buildConfigTab(into stack: NSStackView) {
        let exportButton = NSButton(title: lang.text("导出配置…", "Export Configuration…"), target: self, action: #selector(exportConfiguration))
        let importButton = NSButton(title: lang.text("导入配置…", "Import Configuration…"), target: self, action: #selector(importConfiguration))
        let resetButton = NSButton(title: lang.text("恢复默认设置…", "Reset to Defaults…"), target: self, action: #selector(resetConfiguration))
        configStatusLabel = captionLabel("")
        let configHint = captionLabel(lang.text(
            "配置文件为 JSON，包含除权限外的全部设置；导入后会立即生效并持久化。",
            "The configuration file is JSON and contains all settings except permissions; imported settings apply immediately and persist."
        ))
        addSection(to: stack, title: lang.text("配置管理", "Configuration"), views: [
            row([exportButton, importButton, resetButton]),
            configStatusLabel,
            configHint
        ])

        let version = updateService.currentVersion
        let aboutLabel = captionLabel(lang.text(
            "MouseHover \(version) · MIT License\n原生 macOS 菜单栏悬停触发工具，事件驱动，无第三方依赖。",
            "MouseHover \(version) · MIT License\nNative macOS menu bar hover-trigger utility, event-driven, no third-party dependencies."
        ))
        versionLabel = NSTextField(labelWithString: "")
        versionLabel.font = .systemFont(ofSize: 12, weight: .medium)
        updateStatusLabel = captionLabel("")
        checkUpdatesButton = NSButton(
            title: lang.text("检查更新", "Check for Updates"),
            target: self,
            action: #selector(checkForUpdates)
        )
        installUpdateButton = NSButton(
            title: lang.text("下载并安装更新", "Download & Install Update"),
            target: self,
            action: #selector(installAvailableUpdate)
        )
        installUpdateButton.bezelStyle = .rounded
        let authorLabel = captionLabel(lang.text("作者：lid.guan", "Author: lid.guan"))
        let githubButton = NSButton(
            title: "GitHub: github.com/linger1216/mouse-hover",
            target: self,
            action: #selector(openGitHub)
        )
        githubButton.isBordered = false
        githubButton.contentTintColor = .linkColor
        let emailButton = NSButton(
            title: "Email: lid.guan@gmail.com",
            target: self,
            action: #selector(openEmail)
        )
        emailButton.isBordered = false
        emailButton.contentTintColor = .linkColor
        addSection(to: stack, title: lang.text("关于", "About"), views: [
            aboutLabel,
            versionLabel,
            row([checkUpdatesButton, installUpdateButton]),
            updateStatusLabel,
            authorLabel,
            githubButton,
            emailButton
        ])
    }

    // MARK: - 构建辅助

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
        label.preferredMaxLayoutWidth = 560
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
        refreshTriggerModeUI()
        refreshHotkeyUI()
        refreshDelayUI()
        refreshEffectiveAppsUI()
        refreshTargetUI()
        refreshWindowUI()
        refreshLaunchUI()
        refreshPermissionUI()
        refreshUpdateUI()
        extensionsField.stringValue = store.fileExtensions.joined(separator: ", ")
        customDelayField.stringValue = "\(store.hoverDelayMs)"
        repeatIntervalField.stringValue = "\(store.autoRepeatIntervalMs)"
    }

    private func refreshHotkeyUI() {
        if let hotkey = store.hotkey {
            hotkeyDisplayLabel.stringValue = hotkey.displayString
        } else {
            hotkeyDisplayLabel.stringValue = lang.text("未设置", "Not set")
        }
        clearHotkeyButton.isEnabled = store.hotkey != nil
        recordHotkeyButton.title = hotkeyMonitor != nil
            ? lang.text("按下快捷键…（Esc 取消）", "Press shortcut… (Esc to cancel)")
            : lang.text("录制快捷键", "Record Shortcut")
        if hotkeyMonitor == nil {
            hotkeyErrorLabel.isHidden = true
        }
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
        strictCheckbox.state = store.strictTriggerModifiers ? .on : .off
        strictCheckbox.isEnabled = !noTrigger
        let label = store.triggerModifiers.isEmpty ? lang.text("无", "None") : store.triggerModifiers.displayLabel
        let mode = store.strictTriggerModifiers ? lang.text("严格", "strict") : lang.text("包含", "subset")
        triggerSummaryLabel.stringValue = lang.text("当前：\(label)（\(mode)）", "Current: \(label) (\(mode))")
        triggerWarningLabel.isHidden = !noTrigger
        if noTrigger {
            var warning = lang.text(
                "未设置触发键：鼠标悬停达到延迟就会触发，容易误触。",
                "No trigger key: hovering for the delay will trigger automatically, which is easy to trigger by accident."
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

    private func refreshTriggerModeUI() {
        if let index = HoverTriggerMode.allCases.firstIndex(of: store.triggerMode) {
            triggerModePopup.selectItem(at: index)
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
        effectiveAllAppsCheckbox.state = store.effectiveAllApps ? .on : .off
        effectiveAppsAllWarning.isHidden = !store.effectiveAllApps
        effectiveAppsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, bundleID) in store.effectiveBundleIDs.enumerated() {
            let rowView = makeAppRow(bundleID: bundleID, index: index)
            effectiveAppsStack.addArrangedSubview(rowView)
            rowView.widthAnchor.constraint(equalTo: effectiveAppsStack.widthAnchor).isActive = true
        }
        effectiveAppsStack.alphaValue = store.effectiveAllApps ? 0.45 : 1.0
        effectiveAppsEmptyWarning.isHidden = store.effectiveAllApps || !store.effectiveBundleIDs.isEmpty
        chooseInstalledAppsButton.isEnabled = !store.effectiveAllApps
        addAppFilesButton.isEnabled = !store.effectiveAllApps
        addRunningAppButton.isEnabled = !store.effectiveAllApps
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

        let overridePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        overridePopup.addItems(withTitles: AppActionOverride.allCases.map { $0.displayName(lang) })
        if let overrideIndex = AppActionOverride.allCases.firstIndex(of: store.actionOverride(for: bundleID)) {
            overridePopup.selectItem(at: overrideIndex)
        }
        overridePopup.tag = index
        overridePopup.target = self
        overridePopup.action = #selector(appOverrideChanged(_:))
        overridePopup.isEnabled = !store.effectiveAllApps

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
        removeButton.isEnabled = !store.effectiveAllApps

        let rowView = NSStackView(views: [icon, labels, spacer, overridePopup, removeButton])
        rowView.orientation = .horizontal
        rowView.alignment = .centerY
        rowView.spacing = 8
        return rowView
    }

    private static var excludedBundleIDs: Set<String> {
        var ids = SettingsStore.excludedBundleIDs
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
        fileActionPopup.isEnabled = store.openFiles
        folderActionPopup.isEnabled = store.openFolders
        otherActionPopup.isEnabled = store.openOtherElements
        selectAction(store.fileAction, in: fileActionPopup)
        selectAction(store.folderAction, in: folderActionPopup)
        selectAction(store.otherAction, in: otherActionPopup)
    }

    private func refreshWindowUI() {
        activateWindowCheckbox.state = store.activateInactiveWindow ? .on : .off
        activateAnyAppCheckbox.state = store.activateAnyAppWindow ? .on : .off
        continueAfterActivationCheckbox.state = store.continueActionAfterActivation ? .on : .off
        activateAnyAppCheckbox.isEnabled = store.activateInactiveWindow
        continueAfterActivationCheckbox.isEnabled = store.activateInactiveWindow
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

    @objc private func toggleRecordHotkey() {
        if hotkeyMonitor != nil {
            stopRecordingHotkey()
            refreshHotkeyUI()
        } else {
            startRecordingHotkey()
        }
    }

    @objc private func clearHotkey() {
        stopRecordingHotkey()
        store.setHotkey(nil)
        refreshHotkeyUI()
    }

    private func startRecordingHotkey() {
        stopRecordingHotkey()
        store.isRecordingHotkey = true
        hotkeyErrorLabel.isHidden = true
        hotkeyDisplayLabel.stringValue = lang.text("等待输入…", "Waiting…")
        recordHotkeyButton.title = lang.text("按下快捷键…（Esc 取消）", "Press shortcut… (Esc to cancel)")
        hotkeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                self.stopRecordingHotkey()
                self.refreshHotkeyUI()
                return nil
            }
            let modifiers = Hotkey.modifiers(from: event.modifierFlags)
            if modifiers.isEmpty {
                self.hotkeyErrorLabel.stringValue = self.lang.text(
                    "请按住至少一个修饰键（⌘ / ⌥ / ⌃ / ⇧）",
                    "Hold at least one modifier (⌘ / ⌥ / ⌃ / ⇧)"
                )
                self.hotkeyErrorLabel.isHidden = false
                return nil
            }
            let hotkey = Hotkey(keyCode: event.keyCode, modifiers: modifiers)
            self.store.setHotkey(hotkey)
            self.stopRecordingHotkey()
            self.refreshHotkeyUI()
            return nil
        }
    }

    private func stopRecordingHotkey() {
        if let monitor = hotkeyMonitor {
            NSEvent.removeMonitor(monitor)
            hotkeyMonitor = nil
        }
        store.isRecordingHotkey = false
        if recordHotkeyButton != nil {
            recordHotkeyButton.title = lang.text("录制快捷键", "Record Shortcut")
        }
    }

    @objc private func triggerModeChanged() {
        let index = triggerModePopup.indexOfSelectedItem
        guard HoverTriggerMode.allCases.indices.contains(index) else { return }
        store.triggerMode = HoverTriggerMode.allCases[index]
        refreshTriggerModeUI()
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

    @objc private func strictModifiersChanged() {
        store.strictTriggerModifiers = strictCheckbox.state == .on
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

    @objc private func effectiveAllAppsChanged() {
        store.effectiveAllApps = effectiveAllAppsCheckbox.state == .on
        refreshEffectiveAppsUI()
    }

    @objc private func presentInstalledAppsChooser() {
        let chooser = AppChooserViewController(
            selectedBundleIDs: Set(store.effectiveBundleIDs),
            language: lang
        )
        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 520),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        sheet.title = lang.text("选择已安装 App", "Choose Installed Apps")
        sheet.contentViewController = chooser
        chooser.onDone = { [weak self, weak sheet] ids in
            guard let self else { return }
            if let sheet, let parent = self.view.window { parent.endSheet(sheet) }
            self.applyChooserSelection(ids)
        }
        chooser.onCancel = { [weak self, weak sheet] in
            if let sheet, let parent = self?.view.window { parent.endSheet(sheet) }
        }
        guard let parent = view.window else { return }
        parent.beginSheet(sheet, completionHandler: nil)
    }

    private func applyChooserSelection(_ ids: Set<String>) {
        let excluded = Self.excludedBundleIDs
        let normalized = ids.filter { !$0.isEmpty && !excluded.contains($0) }.sorted()
        if normalized != store.effectiveBundleIDs {
            store.effectiveBundleIDs = normalized
        }
        refreshEffectiveAppsUI()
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

    @objc private func appOverrideChanged(_ sender: NSPopUpButton) {
        guard store.effectiveBundleIDs.indices.contains(sender.tag) else { return }
        let index = sender.indexOfSelectedItem
        guard AppActionOverride.allCases.indices.contains(index) else { return }
        let bundleID = store.effectiveBundleIDs[sender.tag]
        store.setActionOverride(AppActionOverride.allCases[index], for: bundleID)
    }

    @objc private func removeEffectiveApp(_ sender: NSButton) {
        guard !store.effectiveAllApps, store.effectiveBundleIDs.indices.contains(sender.tag) else { return }
        var updated = store.effectiveBundleIDs
        updated.remove(at: sender.tag)
        store.effectiveBundleIDs = updated
        refreshEffectiveAppsUI()
    }

    @objc private func activateWindowChanged() {
        store.activateInactiveWindow = activateWindowCheckbox.state == .on
        refreshWindowUI()
    }

    @objc private func activateAnyAppChanged() {
        store.activateAnyAppWindow = activateAnyAppCheckbox.state == .on
        refreshWindowUI()
    }

    @objc private func continueAfterActivationChanged() {
        store.continueActionAfterActivation = continueAfterActivationCheckbox.state == .on
        refreshWindowUI()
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

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/linger1216/mouse-hover") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openEmail() {
        if let url = URL(string: "mailto:lid.guan@gmail.com") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openAccessibilitySettings() {
        PermissionService.openAccessibilitySettings()
    }

    @objc private func recheckPermission() {
        refreshPermissionUI()
        onPermissionRefresh()
    }

    // MARK: - 检查更新

    func selectConfigurationTab() {
        selectedTabIndex = 2
        tabView?.selectTabViewItem(at: 2)
        refreshUpdateUI()
    }

    private func refreshUpdateUI() {
        versionLabel.stringValue = lang.text("当前版本：\(updateService.currentVersion)", "Current version: \(updateService.currentVersion)")
        let hasUpdate = updateService.cachedRelease.map {
            UpdateVersion.isNewer($0.version, than: updateService.currentVersion)
        } ?? false
        installUpdateButton.isHidden = !hasUpdate
        if hasUpdate, let release = updateService.cachedRelease {
            installUpdateButton.title = lang.text("下载并安装 \(release.version)", "Download & Install \(release.version)")
            if updateStatusLabel.stringValue.isEmpty {
                updateStatusLabel.stringValue = lang.text("发现新版本 \(release.version)", "Update \(release.version) available")
                updateStatusLabel.textColor = .systemOrange
            }
        } else {
            installUpdateButton.title = lang.text("下载并安装更新", "Download & Install Update")
            if updateStatusLabel.stringValue.isEmpty {
                updateStatusLabel.stringValue = lang.text("尚未检查更新", "Not checked yet")
                updateStatusLabel.textColor = .secondaryLabelColor
            }
        }
    }

    private func setUpdateStatus(_ text: String, color: NSColor) {
        updateStatusLabel.stringValue = text
        updateStatusLabel.textColor = color
    }

    private func describeUpdateError(_ error: Error) -> String {
        if let updateError = error as? UpdateServiceError {
            return updateError.message(lang)
        }
        return error.localizedDescription
    }

    @objc private func checkForUpdates() {
        checkUpdatesButton.isEnabled = false
        installUpdateButton.isEnabled = false
        setUpdateStatus(lang.text("正在检查更新…", "Checking for updates…"), color: .secondaryLabelColor)
        updateService.checkForUpdate { [weak self] result in
            guard let self else { return }
            self.checkUpdatesButton.isEnabled = true
            self.installUpdateButton.isEnabled = true
            switch result {
            case let .success(release?):
                self.updateService.cachedRelease = release
                self.installUpdateButton.isHidden = false
                self.installUpdateButton.title = self.lang.text("下载并安装 \(release.version)", "Download & Install \(release.version)")
                self.setUpdateStatus(
                    self.lang.text(
                        "发现新版本 \(release.version)（当前 \(self.updateService.currentVersion)）",
                        "Update \(release.version) available (current \(self.updateService.currentVersion))"
                    ),
                    color: .systemOrange
                )
            case .success(nil):
                self.updateService.cachedRelease = nil
                self.installUpdateButton.isHidden = true
                self.setUpdateStatus(
                    self.lang.text(
                        "已是最新版本（\(self.updateService.currentVersion)）",
                        "You're up to date (\(self.updateService.currentVersion))"
                    ),
                    color: .systemGreen
                )
            case let .failure(error):
                self.installUpdateButton.isHidden = true
                self.setUpdateStatus(
                    self.lang.text(
                        "检查更新失败：\(self.describeUpdateError(error))",
                        "Update check failed: \(self.describeUpdateError(error))"
                    ),
                    color: .systemRed
                )
            }
        }
    }

    @objc private func installAvailableUpdate() {
        guard let release = updateService.cachedRelease else { return }
        checkUpdatesButton.isEnabled = false
        installUpdateButton.isEnabled = false
        setUpdateStatus(
            lang.text("正在下载新版本 \(release.version)…", "Downloading \(release.version)…"),
            color: .secondaryLabelColor
        )
        updateService.downloadUpdate(release) { [weak self] result in
            guard let self else { return }
            switch result {
            case let .failure(error):
                self.checkUpdatesButton.isEnabled = true
                self.installUpdateButton.isEnabled = true
                self.setUpdateStatus(
                    self.lang.text(
                        "下载失败：\(self.describeUpdateError(error))",
                        "Download failed: \(self.describeUpdateError(error))"
                    ),
                    color: .systemRed
                )
            case let .success(dmgURL):
                self.setUpdateStatus(lang.text("正在安装更新…", "Installing update…"), color: .secondaryLabelColor)
                self.updateService.installUpdate(fromDMG: dmgURL, expectedVersion: release.version) { [weak self] result in
                    guard let self else { return }
                    switch result {
                    case let .failure(error):
                        self.checkUpdatesButton.isEnabled = true
                        self.installUpdateButton.isEnabled = true
                        self.setUpdateStatus(
                            self.lang.text(
                                "更新失败：\(self.describeUpdateError(error))",
                                "Update failed: \(self.describeUpdateError(error))"
                            ),
                            color: .systemRed
                        )
                    case .success:
                        self.setUpdateStatus(
                            self.lang.text("更新完成，正在重启…", "Update installed; restarting…"),
                            color: .systemGreen
                        )
                    }
                }
            }
        }
    }

    // MARK: - 配置导入导出

    @objc private func exportConfiguration() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "MouseHover-config.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try store.exportConfiguration()
            try data.write(to: url, options: .atomic)
            showConfigStatus(lang.text("已导出配置：\(url.lastPathComponent)", "Configuration exported: \(url.lastPathComponent)"), color: .systemGreen)
        } catch {
            showConfigStatus(lang.text("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)"), color: .systemRed)
        }
    }

    @objc private func importConfiguration() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            try store.importConfiguration(from: data)
            let loginEnabled = store.launchAtLogin
            do {
                try LaunchAtLoginService.setEnabled(loginEnabled)
                store.launchAtLoginError = (loginEnabled && LaunchAtLoginService.requiresApproval)
                    ? lang.text("已注册，需要在 系统设置 → 通用 → 登录项 中允许。", "Registered, but needs approval in System Settings → General → Login Items.")
                    : nil
            } catch {
                store.launchAtLogin = LaunchAtLoginService.isEnabled
                store.launchAtLoginError = lang.text("开机启动设置失败：\(error.localizedDescription)", "Failed to update launch at login: \(error.localizedDescription)")
            }
            rebuildContent()
            showConfigStatus(lang.text("已导入配置并立即生效。", "Configuration imported and applied."), color: .systemGreen)
        } catch {
            showConfigStatus(lang.text("导入失败：\(error.localizedDescription)", "Import failed: \(error.localizedDescription)"), color: .systemRed)
        }
    }

    @objc private func resetConfiguration() {
        let alert = NSAlert()
        alert.messageText = lang.text("恢复默认设置？", "Reset to defaults?")
        alert.informativeText = lang.text("将重置所有配置（权限不受影响）。", "All settings will be reset (permissions are not affected).")
        alert.addButton(withTitle: lang.text("重置", "Reset"))
        alert.addButton(withTitle: lang.text("取消", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        try? LaunchAtLoginService.setEnabled(false)
        store.launchAtLoginError = nil
        store.resetToDefaults()
        rebuildContent()
        showConfigStatus(lang.text("已恢复默认设置。", "Defaults restored."), color: .systemGreen)
    }

    private func showConfigStatus(_ text: String, color: NSColor) {
        configStatusLabel.stringValue = text
        configStatusLabel.textColor = color
        configStatusLabel.isHidden = false
    }

    // MARK: - NSTabViewDelegate

    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        if let item = tabViewItem, let index = tabView.tabViewItems.firstIndex(of: item) {
            selectedTabIndex = index
            if index == 2 {
                refreshUpdateUI()
            }
        }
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

/// 支持拖拽 .app 文件的 App 列表容器。
final class DropTargetStackView: NSStackView {
    var onDrop: (([URL]) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func appURLs(from info: NSDraggingInfo) -> [URL] {
        let objects = info.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] ?? []
        return objects.filter { $0.pathExtension.lowercased() == "app" }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        appURLs(from: sender).isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = appURLs(from: sender)
        guard !urls.isEmpty else { return false }
        onDrop?(urls)
        return true
    }
}
