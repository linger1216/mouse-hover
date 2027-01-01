import AppKit
import UniformTypeIdentifiers

/// 设置窗口（纯 AppKit，支持中英文切换，分标签页）。
final class SettingsViewController: NSViewController, NSTextFieldDelegate, NSTabViewDelegate {
    let store: SettingsStore
    let onPermissionRefresh: () -> Void
    let updateService: UpdateService

    let presetDelays = [200, 300, 500, 800]
    let modifierOptions: [(set: ModifierSet, title: String)] = [
        ([.option], "⌥ Option"),
        ([.command], "⌘ Command"),
        ([.control], "⌃ Control"),
        ([.shift], "⇧ Shift")
    ]

    var tabView: NSTabView?
    var selectedTabIndex = 0

    // 常规
    var enabledCheckbox: NSButton!
    var languagePopup: NSPopUpButton!
    var noTriggerCheckbox: NSButton!
    var modifierCheckboxes: [(set: ModifierSet, button: NSButton)] = []
    var strictCheckbox: NSButton!
    var triggerModePopup: NSPopUpButton!
    var triggerSummaryLabel: NSTextField!
    var triggerWarningLabel: NSTextField!
    var hotkeyDisplayLabel: NSTextField!
    var recordHotkeyButton: NSButton!
    var clearHotkeyButton: NSButton!
    var hotkeyErrorLabel: NSTextField!
    var hotkeyMonitor: Any?
    var windowCloseObserver: NSObjectProtocol?

    var delayPopup: NSPopUpButton!
    var customDelayRow: NSStackView!
    var customDelayField: NSTextField!
    var customDelayErrorLabel: NSTextField!
    var repeatIntervalField: NSTextField!
    var repeatIntervalErrorLabel: NSTextField!
    var fileDelayField: NSTextField!
    var folderDelayField: NSTextField!
    var otherDelayField: NSTextField!
    var delayOverrideErrorLabel: NSTextField!
    var safeModeCheckbox: NSButton!
    var feedbackCheckbox: NSButton!
    var menuIconPopup: NSPopUpButton!

    var activateWindowCheckbox: NSButton!
    var activateAnyAppCheckbox: NSButton!
    var continueAfterActivationCheckbox: NSButton!

    var launchCheckbox: NSButton!
    var launchErrorLabel: NSTextField!
    var permissionStatusLabel: NSTextField!

    // 目标与 App
    var effectiveAllAppsCheckbox: NSButton!
    var effectiveAppsStack: DropTargetStackView!
    var effectiveAppsEmptyWarning: NSTextField!
    var effectiveAppsAllWarning: NSTextField!
    var chooseInstalledAppsButton: NSButton!
    var addAppFilesButton: NSButton!
    var addRunningAppButton: NSButton!

    var openFilesCheckbox: NSButton!
    var openFoldersCheckbox: NSButton!
    var openOtherCheckbox: NSButton!
    var fileActionPopup: NSPopUpButton!
    var folderActionPopup: NSPopUpButton!
    var otherActionPopup: NSPopUpButton!
    var extensionsField: NSTextField!

    // 配置
    var configStatusLabel: NSTextField!
    var versionLabel: NSTextField!
    var updateStatusLabel: NSTextField!
    var checkUpdatesButton: NSButton!
    var installUpdateButton: NSButton!
    var updateProgressBar: NSProgressIndicator!
    var retryUpdateButton: NSButton!
    var openReleasePageButton: NSButton!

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

    var lang: AppLanguage { store.language }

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

    func rebuildContent() {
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

    func makeTab(title: String, id: String) -> NSStackView {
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

    // MARK: - 目标与 App

    // MARK: - 配置

    // MARK: - 构建辅助

    func addSection(to stack: NSStackView, title: String, views: [NSView]) {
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

    func checkbox(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: self, action: action)
        button.controlSize = .regular
        return button
    }

    func makeDelayOverrideField() -> NSTextField {
        let field = NSTextField()
        field.placeholderString = lang.text("跟随全局", "Global")
        field.widthAnchor.constraint(equalToConstant: 70).isActive = true
        field.delegate = self
        return field
    }

    func makeActionPopup(_ action: Selector) -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.addItems(withTitles: TriggerAction.allCases.map { $0.displayName(lang) })
        popup.target = self
        popup.action = action
        return popup
    }

    func captionLabel(_ text: String, color: NSColor = .secondaryLabelColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = color
        label.preferredMaxLayoutWidth = 560
        return label
    }

    func row(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = spacing
        return row
    }

    // MARK: - 状态刷新

    func refreshAll() {
        refreshLanguageUI()
        refreshTriggerUI()
        refreshTriggerModeUI()
        refreshHotkeyUI()
        refreshDelayUI()
        refreshSafetyUI()
        refreshEffectiveAppsUI()
        refreshTargetUI()
        refreshWindowUI()
        refreshLaunchUI()
        refreshPermissionUI()
        refreshUpdateUI()
        extensionsField.stringValue = store.fileExtensions.joined(separator: ", ")
        customDelayField.stringValue = "\(store.hoverDelayMs)"
        repeatIntervalField.stringValue = "\(store.autoRepeatIntervalMs)"
        refreshDelayOverrideUI()
    }

    func refreshDelayOverrideUI() {
        fileDelayField.stringValue = store.fileHoverDelayMs > 0 ? "\(store.fileHoverDelayMs)" : ""
        folderDelayField.stringValue = store.folderHoverDelayMs > 0 ? "\(store.folderHoverDelayMs)" : ""
        otherDelayField.stringValue = store.otherHoverDelayMs > 0 ? "\(store.otherHoverDelayMs)" : ""
        delayOverrideErrorLabel.isHidden = true
    }

    func refreshSafetyUI() {
        safeModeCheckbox.state = store.safeMode ? .on : .off
        feedbackCheckbox.state = store.feedbackEnabled ? .on : .off
        if let index = MenuBarIcon.allCases.firstIndex(of: store.menuBarIcon) {
            menuIconPopup.selectItem(at: index)
        }
    }

    func refreshTriggerModeUI() {
        if let index = HoverTriggerMode.allCases.firstIndex(of: store.triggerMode) {
            triggerModePopup.selectItem(at: index)
        }
    }

    func selectAction(_ action: TriggerAction, in popup: NSPopUpButton) {
        if let index = TriggerAction.allCases.firstIndex(of: action) {
            popup.selectItem(at: index)
        }
    }

    func selectedAction(from popup: NSPopUpButton) -> TriggerAction? {
        let index = popup.indexOfSelectedItem
        guard TriggerAction.allCases.indices.contains(index) else { return nil }
        return TriggerAction.allCases[index]
    }

    // MARK: - Actions

    // MARK: - 检查更新

    // MARK: - 配置导入导出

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
        } else if field === fileDelayField || field === folderDelayField || field === otherDelayField {
            let text = field.stringValue.trimmingCharacters(in: .whitespaces)
            if text.isEmpty || text == "0" {
                delayOverrideErrorLabel.isHidden = true
                if field === fileDelayField { store.fileHoverDelayMs = 0 }
                if field === folderDelayField { store.folderHoverDelayMs = 0 }
                if field === otherDelayField { store.otherHoverDelayMs = 0 }
            } else if let value = Int(text),
                      value >= SettingsStore.minHoverDelayMs,
                      value <= SettingsStore.maxHoverDelayMs
            {
                delayOverrideErrorLabel.isHidden = true
                if field === fileDelayField { store.fileHoverDelayMs = value }
                if field === folderDelayField { store.folderHoverDelayMs = value }
                if field === otherDelayField { store.otherHoverDelayMs = value }
            } else {
                delayOverrideErrorLabel.isHidden = false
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
