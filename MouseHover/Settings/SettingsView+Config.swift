import AppKit
import UniformTypeIdentifiers

extension SettingsViewController {
    func buildConfigTab(into stack: NSStackView) {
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
        updateProgressBar = NSProgressIndicator()
        updateProgressBar.style = .bar
        updateProgressBar.isIndeterminate = false
        updateProgressBar.minValue = 0
        updateProgressBar.maxValue = 1
        updateProgressBar.doubleValue = 0
        updateProgressBar.isHidden = true
        updateProgressBar.widthAnchor.constraint(equalToConstant: 360).isActive = true
        retryUpdateButton = NSButton(title: lang.text("重试", "Retry"), target: self, action: #selector(retryUpdateAction))
        retryUpdateButton.isHidden = true
        openReleasePageButton = NSButton(title: lang.text("打开发布页", "Open Release Page"), target: self, action: #selector(openReleasePage))
        openReleasePageButton.isHidden = true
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
            updateProgressBar,
            row([checkUpdatesButton, installUpdateButton, retryUpdateButton, openReleasePageButton]),
            updateStatusLabel,
            authorLabel,
            githubButton,
            emailButton
        ])
    }

    @objc func openGitHub() {
        if let url = URL(string: "https://github.com/linger1216/mouse-hover") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func openEmail() {
        if let url = URL(string: "mailto:lid.guan@gmail.com") {
            NSWorkspace.shared.open(url)
        }
    }

    func selectConfigurationTab() {
        selectedTabIndex = 2
        tabView?.selectTabViewItem(at: 2)
        refreshUpdateUI()
    }

    func refreshUpdateUI() {
        versionLabel.stringValue = lang.text("当前版本：\(updateService.currentVersion)", "Current version: \(updateService.currentVersion)")
        let hasUpdate = updateService.cachedRelease.map {
            UpdateVersion.isNewer($0.version, than: updateService.currentVersion)
        } ?? false
        installUpdateButton.isHidden = !hasUpdate
        retryUpdateButton.isHidden = true
        openReleasePageButton.isHidden = true
        updateProgressBar.isHidden = true
        updateProgressBar.doubleValue = 0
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

    func setUpdateStatus(_ text: String, color: NSColor) {
        updateStatusLabel.stringValue = text
        updateStatusLabel.textColor = color
    }

    func describeUpdateError(_ error: Error) -> String {
        if let updateError = error as? UpdateServiceError {
            return updateError.message(lang)
        }
        return error.localizedDescription
    }

    @objc func retryUpdateAction() {
        if updateService.cachedRelease != nil {
            installAvailableUpdate()
        } else {
            checkForUpdates()
        }
    }

    @objc func openReleasePage() {
        if let url = URL(string: "https://github.com/linger1216/mouse-hover/releases/latest") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func checkForUpdates() {
        checkUpdatesButton.isEnabled = false
        installUpdateButton.isEnabled = false
        retryUpdateButton.isHidden = true
        openReleasePageButton.isHidden = true
        updateProgressBar.isHidden = true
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
                self.checkUpdatesButton.isEnabled = true
                self.retryUpdateButton.isHidden = false
                self.openReleasePageButton.isHidden = false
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

    @objc func installAvailableUpdate() {
        guard let release = updateService.cachedRelease else { return }
        checkUpdatesButton.isEnabled = false
        installUpdateButton.isEnabled = false
        retryUpdateButton.isHidden = true
        openReleasePageButton.isHidden = true
        updateProgressBar.isHidden = false
        updateProgressBar.doubleValue = 0
        setUpdateStatus(
            lang.text("正在下载新版本 \(release.version)…", "Downloading \(release.version)…"),
            color: .secondaryLabelColor
        )
        updateService.downloadUpdate(release, progress: { [weak self] fraction in
            self?.updateProgressBar.doubleValue = fraction
        }) { [weak self] result in
            guard let self else { return }
            self.updateProgressBar.isHidden = true
            switch result {
            case let .failure(error):
                self.checkUpdatesButton.isEnabled = true
                self.installUpdateButton.isEnabled = true
                self.retryUpdateButton.isHidden = false
                self.openReleasePageButton.isHidden = false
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
                        self.retryUpdateButton.isHidden = false
                        self.openReleasePageButton.isHidden = false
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

    @objc func exportConfiguration() {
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

    @objc func importConfiguration() {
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

    @objc func resetConfiguration() {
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

    func showConfigStatus(_ text: String, color: NSColor) {
        configStatusLabel.stringValue = text
        configStatusLabel.textColor = color
        configStatusLabel.isHidden = false
    }
}
