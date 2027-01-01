import AppKit
import UniformTypeIdentifiers

extension SettingsViewController {
    func buildTargetsTab(into stack: NSStackView) {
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

    func refreshEffectiveAppsUI() {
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

    func makeAppRow(bundleID: String, index: Int) -> NSView {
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

    static var excludedBundleIDs: Set<String> {
        var ids = SettingsStore.excludedBundleIDs
        if let selfID = Bundle.main.bundleIdentifier {
            ids.insert(selfID)
        }
        return ids
    }

    static func applicationURL(forBundleID bundleID: String) -> URL? {
        if bundleID == "com.apple.finder" {
            return URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    static func applicationName(forBundleID bundleID: String, url: URL?) -> String? {
        guard let url, let bundle = Bundle(url: url) else { return nil }
        return (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? bundleID
    }

    func refreshTargetUI() {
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

    @objc func fileActionChanged() {
        guard let action = selectedAction(from: fileActionPopup) else { return }
        store.fileAction = action
    }

    @objc func folderActionChanged() {
        guard let action = selectedAction(from: folderActionPopup) else { return }
        store.folderAction = action
    }

    @objc func otherActionChanged() {
        guard let action = selectedAction(from: otherActionPopup) else { return }
        store.otherAction = action
    }

    @objc func effectiveAllAppsChanged() {
        store.effectiveAllApps = effectiveAllAppsCheckbox.state == .on
        refreshEffectiveAppsUI()
    }

    @objc func presentInstalledAppsChooser() {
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

    func applyChooserSelection(_ ids: Set<String>) {
        let excluded = Self.excludedBundleIDs
        let normalized = ids.filter { !$0.isEmpty && !excluded.contains($0) }.sorted()
        if normalized != store.effectiveBundleIDs {
            store.effectiveBundleIDs = normalized
        }
        refreshEffectiveAppsUI()
    }

    @objc func addApps() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.applicationBundle]
        panel.message = lang.text("选择要生效的 App（可多选）", "Choose apps where MouseHover is active (multiple selection)")
        guard panel.runModal() == .OK else { return }
        addBundleIDs(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
    }

    @objc func showRunningAppsMenu(_ sender: NSButton) {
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

    @objc func addRunningAppChosen(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        addBundleIDs([id])
    }

    func addBundleIDs(_ ids: [String]) {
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

    @objc func appOverrideChanged(_ sender: NSPopUpButton) {
        guard store.effectiveBundleIDs.indices.contains(sender.tag) else { return }
        let index = sender.indexOfSelectedItem
        guard AppActionOverride.allCases.indices.contains(index) else { return }
        let bundleID = store.effectiveBundleIDs[sender.tag]
        store.setActionOverride(AppActionOverride.allCases[index], for: bundleID)
    }

    @objc func removeEffectiveApp(_ sender: NSButton) {
        guard !store.effectiveAllApps, store.effectiveBundleIDs.indices.contains(sender.tag) else { return }
        var updated = store.effectiveBundleIDs
        updated.remove(at: sender.tag)
        store.effectiveBundleIDs = updated
        refreshEffectiveAppsUI()
    }

    @objc func targetOptionChanged() {
        store.openFiles = openFilesCheckbox.state == .on
        store.openFolders = openFoldersCheckbox.state == .on
        store.openOtherElements = openOtherCheckbox.state == .on
        refreshTargetUI()
    }
}
