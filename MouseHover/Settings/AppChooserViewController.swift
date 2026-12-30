import AppKit

struct AppCandidate: Equatable {
    let bundleID: String
    let name: String
    let url: URL?
}

/// 可搜索的已安装 App 多选列表（sheet）。
final class AppChooserViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onDone: ((Set<String>) -> Void)?
    var onCancel: (() -> Void)?

    private let allApps: [AppCandidate]
    private var filteredApps: [AppCandidate]
    private var selectedBundleIDs: Set<String>
    private let language: AppLanguage
    private let searchField = NSSearchField()
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()

    init(selectedBundleIDs: Set<String>, language: AppLanguage) {
        self.selectedBundleIDs = selectedBundleIDs
        self.language = language
        let candidates = Self.installedApps(excluding: selectedBundleIDs)
        var combined = candidates
        for bundleID in selectedBundleIDs.sorted() where !combined.contains(where: { $0.bundleID == bundleID }) {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            let name = url.flatMap { Bundle(url: $0)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String }
                ?? url.flatMap { Bundle(url: $0)?.object(forInfoDictionaryKey: "CFBundleName") as? String }
                ?? bundleID
            combined.append(AppCandidate(bundleID: bundleID, name: name, url: url))
        }
        combined.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        self.allApps = combined
        self.filteredApps = combined
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 540, height: 520))
        view = root

        searchField.placeholderString = language.text("搜索 App 名称或 bundle ID", "Search app name or bundle ID")
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(searchField)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("app"))
        column.title = ""
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 40
        tableView.selectionHighlightStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.usesAutomaticRowHeights = false

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scrollView)

        let cancelButton = NSButton(title: language.text("取消", "Cancel"), target: self, action: #selector(cancel))
        let doneButton = NSButton(title: language.text("完成", "Done"), target: self, action: #selector(done))
        doneButton.keyEquivalent = "\r"
        let buttons = NSStackView(views: [NSView(), cancelButton, doneButton])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        buttons.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(buttons)

        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            searchField.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            scrollView.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            scrollView.bottomAnchor.constraint(equalTo: buttons.topAnchor, constant: -12),
            buttons.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            buttons.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            buttons.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14)
        ])
    }

    private static func installedApps(excluding bundleIDs: Set<String>) -> [AppCandidate] {
        var excluded = bundleIDs
        excluded.formUnion(["com.apple.loginwindow", "com.mousehover.app"])
        if let selfID = Bundle.main.bundleIdentifier { excluded.insert(selfID) }

        let directories = [
            "/Applications",
            "/System/Applications",
            "/System/Applications/Utilities",
            "\(NSHomeDirectory())/Applications"
        ]
        var seen = Set<String>()
        var apps: [AppCandidate] = []
        for directory in directories {
            guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory) else { continue }
            for entry in entries where entry.hasSuffix(".app") {
                let url = URL(fileURLWithPath: directory).appendingPathComponent(entry)
                guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { continue }
                guard !excluded.contains(bundleID), seen.insert(bundleID).inserted else { continue }
                let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? entry
                apps.append(AppCandidate(bundleID: bundleID, name: name, url: url))
            }
        }
        return apps
    }

    // MARK: - Actions

    @objc private func cancel() {
        onCancel?()
    }

    @objc private func done() {
        onDone?(selectedBundleIDs)
    }

    @objc private func toggleApp(_ sender: NSButton) {
        guard filteredApps.indices.contains(sender.tag) else { return }
        let bundleID = filteredApps[sender.tag].bundleID
        if sender.state == .on {
            selectedBundleIDs.insert(bundleID)
        } else {
            selectedBundleIDs.remove(bundleID)
        }
    }

    // MARK: - Search

    func controlTextDidChange(_ obj: Notification) {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            filteredApps = allApps
        } else {
            filteredApps = allApps.filter {
                $0.name.lowercased().contains(query) || $0.bundleID.lowercased().contains(query)
            }
        }
        tableView.reloadData()
    }

    // MARK: - Table

    func numberOfRows(in tableView: NSTableView) -> Int {
        filteredApps.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard filteredApps.indices.contains(row) else { return nil }
        let app = filteredApps[row]
        let identifier = NSUserInterfaceItemIdentifier("AppCheckRow")
        let rowView: AppCheckRowView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? AppCheckRowView {
            rowView = reused
        } else {
            rowView = AppCheckRowView(identifier: identifier)
        }
        rowView.configure(app: app, checked: selectedBundleIDs.contains(app.bundleID), tag: row, target: self, action: #selector(toggleApp(_:)))
        return rowView
    }
}

private final class AppCheckRowView: NSTableCellView {
    private let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let idLabel = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        checkbox.translatesAutoresizingMaskIntoConstraints = true
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = true
        nameLabel.font = .systemFont(ofSize: 12, weight: .medium)
        nameLabel.lineBreakMode = .byTruncatingTail
        idLabel.font = .systemFont(ofSize: 10)
        idLabel.textColor = .secondaryLabelColor
        idLabel.lineBreakMode = .byTruncatingMiddle

        // 使用 autoresizing，避免 NSTableView 重用视图时的约束冲突
        checkbox.frame = NSRect(x: 4, y: 10, width: 20, height: 20)
        iconView.frame = NSRect(x: 30, y: 4, width: 32, height: 32)
        nameLabel.frame = NSRect(x: 70, y: 20, width: 440, height: 16)
        idLabel.frame = NSRect(x: 70, y: 4, width: 440, height: 14)
        nameLabel.autoresizingMask = [.width]
        idLabel.autoresizingMask = [.width]
        checkbox.autoresizingMask = []
        addSubview(checkbox)
        addSubview(iconView)
        addSubview(nameLabel)
        addSubview(idLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(app: AppCandidate, checked: Bool, tag: Int, target: AnyObject, action: Selector) {
        checkbox.target = target
        checkbox.action = action
        checkbox.tag = tag
        checkbox.state = checked ? .on : .off
        if let url = app.url {
            iconView.image = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            iconView.image = NSImage(named: NSImage.applicationIconName)
        }
        nameLabel.stringValue = app.name
        idLabel.stringValue = app.bundleID
    }
}
