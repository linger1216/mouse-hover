import AppKit
import UniformTypeIdentifiers

extension SettingsViewController {
    func buildGeneralTab(into stack: NSStackView) {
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
        fileDelayField = makeDelayOverrideField()
        folderDelayField = makeDelayOverrideField()
        otherDelayField = makeDelayOverrideField()
        delayOverrideErrorLabel = captionLabel(
            lang.text("分目标延迟请留空、填 0 或 100–2000 之间的整数毫秒", "Per-target delay: leave empty, 0, or an integer between 100 and 2000 ms"),
            color: .systemOrange
        )
        let overrideHint = captionLabel(lang.text(
            "分目标悬停延迟（毫秒）：留空或 0 跟随全局；安全模式开启时“其他界面元素”额外等待 300 ms。",
            "Per-target hover delay (ms): empty or 0 follows the global delay; with Safe mode on, other UI elements wait an extra 300 ms."
        ))
        addSection(to: stack, title: lang.text("悬停时间", "Hover Delay"), views: [
            row([NSTextField(labelWithString: lang.text("悬停时间", "Hover delay")), delayPopup]),
            customDelayRow,
            customDelayErrorLabel,
            delayHint,
            row([NSTextField(labelWithString: lang.text("自动重复间隔", "Auto-repeat interval")), repeatIntervalField, NSTextField(labelWithString: "ms")]),
            repeatIntervalErrorLabel,
            repeatHint,
            row([NSTextField(labelWithString: lang.text("文件延迟", "File delay")), fileDelayField, NSTextField(labelWithString: "ms")]),
            row([NSTextField(labelWithString: lang.text("文件夹延迟", "Folder delay")), folderDelayField, NSTextField(labelWithString: "ms")]),
            row([NSTextField(labelWithString: lang.text("其他元素延迟", "Other element delay")), otherDelayField, NSTextField(labelWithString: "ms")]),
            delayOverrideErrorLabel,
            overrideHint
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

        safeModeCheckbox = checkbox(
            lang.text("安全模式（按钮等界面元素额外等待 300 ms）", "Safe mode (buttons and other UI elements wait an extra 300 ms)"),
            action: #selector(safeModeChanged)
        )
        feedbackCheckbox = checkbox(
            lang.text("触发时播放提示音并在鼠标处显示动画", "Play a sound and show a cursor animation on trigger"),
            action: #selector(feedbackChanged)
        )
        menuIconPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        menuIconPopup.addItems(withTitles: MenuBarIcon.allCases.map { $0.displayName(lang) })
        menuIconPopup.target = self
        menuIconPopup.action = #selector(menuIconChanged)
        let safetyHint = captionLabel(lang.text(
            "安全模式降低“其他界面元素”的误触风险；密码框与文本输入框始终不会触发。提示音与鼠标动画可随时关闭，菜单栏图标不会变化。",
            "Safe mode reduces accidental clicks on other UI elements; password fields and text inputs never trigger. Sound and cursor animation can be turned off anytime; the menu bar icon does not change."
        ))
        addSection(to: stack, title: lang.text("安全与反馈", "Safety & Feedback"), views: [
            safeModeCheckbox,
            feedbackCheckbox,
            row([NSTextField(labelWithString: lang.text("菜单栏图标", "Menu bar icon")), menuIconPopup]),
            safetyHint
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

    func refreshHotkeyUI() {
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

    func refreshLanguageUI() {
        if let index = AppLanguage.allCases.firstIndex(of: store.language) {
            languagePopup.selectItem(at: index)
        }
    }

    func refreshTriggerUI() {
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

    func refreshDelayUI() {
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
        refreshDelayOverrideUI()
    }

    func refreshWindowUI() {
        activateWindowCheckbox.state = store.activateInactiveWindow ? .on : .off
        activateAnyAppCheckbox.state = store.activateAnyAppWindow ? .on : .off
        continueAfterActivationCheckbox.state = store.continueActionAfterActivation ? .on : .off
        activateAnyAppCheckbox.isEnabled = store.activateInactiveWindow
        continueAfterActivationCheckbox.isEnabled = store.activateInactiveWindow
    }

    func refreshLaunchUI() {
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

    func refreshPermissionUI() {
        let granted = PermissionService.isTrusted
        permissionStatusLabel.stringValue = granted
            ? lang.text("辅助功能权限：已授予", "Accessibility permission: granted")
            : lang.text("辅助功能权限：未授予", "Accessibility permission: not granted")
        permissionStatusLabel.textColor = granted ? .systemGreen : .systemOrange
    }

    @objc func enabledChanged() {
        store.enabled = enabledCheckbox.state == .on
        refreshTriggerUI()
    }

    @objc func languageChanged() {
        let index = languagePopup.indexOfSelectedItem
        guard AppLanguage.allCases.indices.contains(index) else { return }
        let selected = AppLanguage.allCases[index]
        guard selected != store.language else { return }
        store.language = selected
        rebuildContent()
        view.window?.title = selected.text("MouseHover 设置", "MouseHover Settings")
        view.window?.makeFirstResponder(nil)
    }

    @objc func toggleRecordHotkey() {
        if hotkeyMonitor != nil {
            stopRecordingHotkey()
            refreshHotkeyUI()
        } else {
            startRecordingHotkey()
        }
    }

    @objc func clearHotkey() {
        stopRecordingHotkey()
        store.setHotkey(nil)
        refreshHotkeyUI()
    }

    func startRecordingHotkey() {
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

    func stopRecordingHotkey() {
        if let monitor = hotkeyMonitor {
            NSEvent.removeMonitor(monitor)
            hotkeyMonitor = nil
        }
        store.isRecordingHotkey = false
        if recordHotkeyButton != nil {
            recordHotkeyButton.title = lang.text("录制快捷键", "Record Shortcut")
        }
    }

    @objc func triggerModeChanged() {
        let index = triggerModePopup.indexOfSelectedItem
        guard HoverTriggerMode.allCases.indices.contains(index) else { return }
        store.triggerMode = HoverTriggerMode.allCases[index]
        refreshTriggerModeUI()
    }

    @objc func safeModeChanged() {
        store.safeMode = safeModeCheckbox.state == .on
    }

    @objc func feedbackChanged() {
        store.feedbackEnabled = feedbackCheckbox.state == .on
    }

    @objc func menuIconChanged() {
        let index = menuIconPopup.indexOfSelectedItem
        guard MenuBarIcon.allCases.indices.contains(index) else { return }
        store.menuBarIcon = MenuBarIcon.allCases[index]
    }

    @objc func noTriggerChanged() {
        if noTriggerCheckbox.state == .on {
            store.triggerModifiers = []
        } else if store.triggerModifiers.isEmpty {
            store.triggerModifiers = [.option]
        }
        refreshTriggerUI()
    }

    @objc func modifierChanged(_ sender: NSButton) {
        guard modifierOptions.indices.contains(sender.tag) else { return }
        let modifier = modifierOptions[sender.tag].set
        if sender.state == .on {
            store.triggerModifiers.insert(modifier)
        } else {
            store.triggerModifiers.remove(modifier)
        }
        refreshTriggerUI()
    }

    @objc func strictModifiersChanged() {
        store.strictTriggerModifiers = strictCheckbox.state == .on
        refreshTriggerUI()
    }

    @objc func delayPopupChanged() {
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

    @objc func activateWindowChanged() {
        store.activateInactiveWindow = activateWindowCheckbox.state == .on
        refreshWindowUI()
    }

    @objc func activateAnyAppChanged() {
        store.activateAnyAppWindow = activateAnyAppCheckbox.state == .on
        refreshWindowUI()
    }

    @objc func continueAfterActivationChanged() {
        store.continueActionAfterActivation = continueAfterActivationCheckbox.state == .on
        refreshWindowUI()
    }

    @objc func launchAtLoginChanged() {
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

    @objc func openAccessibilitySettings() {
        PermissionService.openAccessibilitySettings()
    }

    @objc func recheckPermission() {
        refreshPermissionUI()
        onPermissionRefresh()
    }
}
