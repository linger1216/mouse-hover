import AppKit
import Foundation

extension Notification.Name {
    static let mouseHoverUpdateAvailable = Notification.Name("MouseHoverUpdateAvailable")
}

enum UpdateVersion {
    static func normalize(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasPrefix("v") || value.hasPrefix("V") {
            value.removeFirst()
        }
        return value
    }

    static func components(_ raw: String) -> [Int] {
        let normalized = normalize(raw)
        let core = normalized.split(separator: "-").first.map(String.init) ?? normalized
        return core.split(separator: ".").map { part in
            let digits = part.prefix { $0.isNumber }
            return Int(digits) ?? 0
        }
    }

    static func compare(_ lhs: String, _ rhs: String) -> Int {
        let left = components(lhs)
        let right = components(rhs)
        let count = max(left.count, right.count)
        for index in 0..<count {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b ? 1 : -1 }
        }
        return 0
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        compare(candidate, current) > 0
    }
}

struct UpdateRelease: Equatable {
    let version: String
    let tagName: String
    let assetName: String
    let assetURL: URL
    let notes: String?
    let htmlURL: URL?
}

enum UpdateServiceError: LocalizedError, Equatable {
    case invalidResponse
    case httpStatus(Int)
    case noDMGAsset
    case invalidVersion
    case downloadFailed(String)
    case notRunningFromAppBundle
    case mountFailed(String)
    case appNotFoundInDMG
    case invalidBundle
    case signatureInvalid(String)
    case installFailed(String)

    func message(_ language: AppLanguage) -> String {
        switch self {
        case .invalidResponse:
            return language.text("更新服务响应无效", "Invalid update response")
        case let .httpStatus(code):
            return language.text("HTTP \(code)（可能暂无 Release 或触发限流）", "HTTP \(code) (no release yet or rate limited)")
        case .noDMGAsset:
            return language.text("Release 中没有 DMG 安装包", "Release has no DMG asset")
        case .invalidVersion:
            return language.text("Release 版本号无效", "Invalid release version")
        case let .downloadFailed(message):
            return language.text("下载失败：\(message)", "Download failed: \(message)")
        case .notRunningFromAppBundle:
            return language.text("仅支持从 .app 运行自动更新", "Auto-update requires running from a .app bundle")
        case let .mountFailed(message):
            return language.text("挂载 DMG 失败：\(message)", "Failed to mount DMG: \(message)")
        case .appNotFoundInDMG:
            return language.text("DMG 中未找到 MouseHover.app", "MouseHover.app not found in DMG")
        case .invalidBundle:
            return language.text("下载的 App 标识不匹配", "Downloaded app bundle identifier mismatch")
        case let .signatureInvalid(message):
            return language.text("签名校验失败：\(message)", "Signature verification failed: \(message)")
        case let .installFailed(message):
            return language.text("安装失败：\(message)", "Installation failed: \(message)")
        }
    }

    var errorDescription: String? {
        message(.chinese)
    }
}

/// 自动更新：检查 GitHub Release、下载 DMG、校验并替换当前 App 后重启。
final class UpdateService {
    static let shared = UpdateService()
    static let owner = "linger1216"
    static let repo = "mouse-hover"

    private struct GitHubRelease: Decodable {
        let tagName: String
        let body: String?
        let htmlURL: URL?
        let assets: [GitHubAsset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case body
            case htmlURL = "html_url"
            case assets
        }
    }

    private struct GitHubAsset: Decodable {
        let name: String
        let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    private let session: URLSession
    private let currentVersionProvider: () -> String
    private let bundleIdentifierProvider: () -> String?
    private let currentAppURLProvider: () -> URL

    /// 最近一次检查发现的新版本（主线程读写）。
    var cachedRelease: UpdateRelease?

    init(
        session: URLSession = .shared,
        currentVersionProvider: @escaping () -> String = {
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        },
        bundleIdentifierProvider: @escaping () -> String? = { Bundle.main.bundleIdentifier },
        currentAppURLProvider: @escaping () -> URL = { Bundle.main.bundleURL }
    ) {
        self.session = session
        self.currentVersionProvider = currentVersionProvider
        self.bundleIdentifierProvider = bundleIdentifierProvider
        self.currentAppURLProvider = currentAppURLProvider
    }

    var currentVersion: String {
        currentVersionProvider()
    }

    func checkForUpdate(completion: @escaping (Result<UpdateRelease?, Error>) -> Void) {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.owner)/\(Self.repo)/releases/latest") else {
            completion(.failure(UpdateServiceError.invalidResponse))
            return
        }
        let current = currentVersion
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MouseHover/\(current)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        session.dataTask(with: request) { data, response, error in
            let result: Result<UpdateRelease?, Error>
            if let error {
                result = .failure(error)
            } else {
                do {
                    guard let http = response as? HTTPURLResponse else {
                        throw UpdateServiceError.invalidResponse
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        throw UpdateServiceError.httpStatus(http.statusCode)
                    }
                    guard let data else { throw UpdateServiceError.invalidResponse }
                    let release = try Self.parseRelease(data: data)
                    result = .success(UpdateVersion.isNewer(release.version, than: current) ? release : nil)
                } catch {
                    result = .failure(error)
                }
            }
            DispatchQueue.main.async {
                completion(result)
            }
        }.resume()
    }

    /// 启动后静默检查一次更新，发现新版本时发出通知。
    func autoCheckForUpdate() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.checkForUpdate { [weak self] result in
                guard case let .success(release?) = result else { return }
                self?.cachedRelease = release
                NotificationCenter.default.post(name: .mouseHoverUpdateAvailable, object: release)
            }
        }
    }

    func downloadUpdate(
        _ release: UpdateRelease,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        downloadUpdate(release, progress: nil, completion: completion)
    }

    func downloadUpdate(
        _ release: UpdateRelease,
        progress: ((Double) -> Void)?,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        var request = URLRequest(url: release.assetURL)
        request.setValue("MouseHover/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120

        let delegate = UpdateDownloadDelegate(progress: progress, completion: completion)
        let downloadSession = URLSession(
            configuration: session.configuration,
            delegate: delegate,
            delegateQueue: nil
        )
        delegate.session = downloadSession
        downloadSession.downloadTask(with: request).resume()
    }

    /// 下载更新包的后续步骤：挂载、校验、替换 App 并重启（在主线程回调）。
    func installUpdate(
        fromDMG dmgURL: URL,
        expectedVersion: String?,
        relaunchAfterInstall: Bool = true,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        let currentAppURL = currentAppURLProvider()
        let bundleID = bundleIdentifierProvider()
        DispatchQueue.global(qos: .userInitiated).async {
            let result: Result<URL, Error>
            do {
                let installed = try Self.performInstall(
                    dmgURL: dmgURL,
                    currentAppURL: currentAppURL,
                    bundleID: bundleID,
                    expectedVersion: expectedVersion
                )
                result = .success(installed)
            } catch {
                result = .failure(error)
            }
            DispatchQueue.main.async {
                completion(result)
                if relaunchAfterInstall, case let .success(installedURL) = result {
                    Self.relaunch(appURL: installedURL)
                }
            }
        }
    }

    // MARK: - 解析/安装实现

    static func parseRelease(data: Data) throws -> UpdateRelease {
        let decoded = try JSONDecoder().decode(GitHubRelease.self, from: data)
        let version = UpdateVersion.normalize(decoded.tagName)
        guard !version.isEmpty, version.first?.isNumber == true else {
            throw UpdateServiceError.invalidVersion
        }
        let dmgs = decoded.assets.filter { $0.name.lowercased().hasSuffix(".dmg") }
        let preferred = dmgs.first(where: { !isArchSpecificDMG($0.name) }) ?? dmgs.first
        guard let asset = preferred else {
            throw UpdateServiceError.noDMGAsset
        }
        return UpdateRelease(
            version: version,
            tagName: decoded.tagName,
            assetName: asset.name,
            assetURL: asset.browserDownloadURL,
            notes: decoded.body,
            htmlURL: decoded.htmlURL
        )
    }

    private static func isArchSpecificDMG(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasSuffix("-arm64.dmg") || lower.hasSuffix("-x86_64.dmg")
    }

    private static func performInstall(
        dmgURL: URL,
        currentAppURL: URL,
        bundleID: String?,
        expectedVersion: String?
    ) throws -> URL {
        guard currentAppURL.pathExtension.lowercased() == "app" else {
            throw UpdateServiceError.notRunningFromAppBundle
        }
        let fileManager = FileManager.default
        let mountPoint = fileManager.temporaryDirectory
            .appendingPathComponent("MouseHover-mount-\(UUID().uuidString)")
        try fileManager.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        defer {
            _ = try? runProcess("/usr/bin/hdiutil", ["detach", mountPoint.path, "-quiet"])
            try? fileManager.removeItem(at: mountPoint)
            try? fileManager.removeItem(at: dmgURL)
        }

        let attach = try runProcess(
            "/usr/bin/hdiutil",
            ["attach", "-nobrowse", "-readonly", "-mountpoint", mountPoint.path, dmgURL.path]
        )
        guard attach.status == 0 else {
            throw UpdateServiceError.mountFailed(attach.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let contents = (try? fileManager.contentsOfDirectory(at: mountPoint, includingPropertiesForKeys: nil)) ?? []
        guard let newAppURL = contents.first(where: { $0.lastPathComponent == "MouseHover.app" && $0.pathExtension.lowercased() == "app" })
            ?? contents.first(where: { $0.pathExtension.lowercased() == "app" })
        else {
            throw UpdateServiceError.appNotFoundInDMG
        }

        if let bundleID {
            guard Bundle(url: newAppURL)?.bundleIdentifier == bundleID else {
                throw UpdateServiceError.invalidBundle
            }
        }
        if let expectedVersion {
            let downloadedVersion = Bundle(url: newAppURL)?
                .object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            guard UpdateVersion.compare(downloadedVersion, expectedVersion) >= 0 else {
                throw UpdateServiceError.installFailed("version mismatch")
            }
        }

        let verify = try runProcess("/usr/bin/codesign", ["--verify", "--deep", "--strict", newAppURL.path])
        guard verify.status == 0 else {
            throw UpdateServiceError.signatureInvalid(
                verify.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }

        let parent = currentAppURL.deletingLastPathComponent()
        let stagedURL = parent.appendingPathComponent(".MouseHover-update-\(UUID().uuidString).app")
        let backupURL = parent.appendingPathComponent(".MouseHover-backup-\(UUID().uuidString).app")

        let copy = try runProcess("/usr/bin/ditto", [newAppURL.path, stagedURL.path])
        guard copy.status == 0 else {
            try? fileManager.removeItem(at: stagedURL)
            throw UpdateServiceError.installFailed(copy.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        do {
            try fileManager.moveItem(at: currentAppURL, to: backupURL)
            do {
                try fileManager.moveItem(at: stagedURL, to: currentAppURL)
            } catch {
                try? fileManager.moveItem(at: backupURL, to: currentAppURL)
                throw error
            }
            try? fileManager.removeItem(at: backupURL)
            return currentAppURL
        } catch {
            try? fileManager.removeItem(at: stagedURL)
            if error is UpdateServiceError { throw error }
            throw UpdateServiceError.installFailed(error.localizedDescription)
        }
    }

    private static func runProcess(_ launchPath: String, _ arguments: [String]) throws -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus,
            String(data: outData, encoding: .utf8) ?? "",
            String(data: errData, encoding: .utf8) ?? ""
        )
    }

    private static func relaunch(appURL: URL) {
        let escaped = appURL.path.replacingOccurrences(of: "'", with: "'\\''")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open '\(escaped)'"]
        try? process.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            NSApp.terminate(nil)
        }
    }
}

/// 带下载进度的 URLSession 下载代理。
private final class UpdateDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    private let progress: ((Double) -> Void)?
    private let completion: (Result<URL, Error>) -> Void
    var session: URLSession?
    private var finished = false

    init(progress: ((Double) -> Void)?, completion: @escaping (Result<URL, Error>) -> Void) {
        self.progress = progress
        self.completion = completion
    }

    private func finish(_ result: Result<URL, Error>) {
        guard !finished else { return }
        finished = true
        DispatchQueue.main.async { [completion] in
            completion(result)
        }
        session?.finishTasksAndInvalidate()
        session = nil
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
        if let progress {
            DispatchQueue.main.async { progress(fraction) }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            finish(.failure(UpdateServiceError.httpStatus(http.statusCode)))
            return
        }
        do {
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("MouseHover-update-\(UUID().uuidString).dmg")
            try? FileManager.default.removeItem(at: destination)
            do {
                try FileManager.default.moveItem(at: location, to: destination)
            } catch {
                try FileManager.default.copyItem(at: location, to: destination)
            }
            finish(.success(destination))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(.failure(error))
        }
    }
}
