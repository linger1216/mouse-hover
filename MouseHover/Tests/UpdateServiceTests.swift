import Foundation
import XCTest
@testable import MouseHover

final class UpdateServiceTests: XCTestCase {
    private final class MockURLProtocol: URLProtocol {
        static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let handler = Self.handler else {
                client?.urlProtocol(self, didFailWithError: NSError(domain: "Mock", code: 1))
                return
            }
            do {
                let (response, data) = try handler(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }

        override func stopLoading() {}
    }

    private func makeService(currentVersion: String = "0.1.0", appURL: URL = URL(fileURLWithPath: "/tmp/MouseHover.app")) -> UpdateService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        return UpdateService(
            session: session,
            currentVersionProvider: { currentVersion },
            bundleIdentifierProvider: { "com.mousehover.app" },
            currentAppURLProvider: { appURL }
        )
    }

    private func spin(_ interval: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(interval))
    }

    private func releaseJSON(tag: String, assetName: String = "MouseHover-0.1.1.dmg") -> Data {
        let json: [String: Any] = [
            "tag_name": tag,
            "body": "Release notes",
            "html_url": "https://github.com/linger1216/mouse-hover/releases/tag/\(tag)",
            "assets": [
                ["name": "notes.txt", "browser_download_url": "https://example.com/notes.txt"],
                ["name": assetName, "browser_download_url": "https://example.com/\(assetName)"]
            ]
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }

    private func httpResponse(_ status: Int, url: URL) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    func testVersionComparison() {
        XCTAssertEqual(UpdateVersion.normalize("v0.1.2"), "0.1.2")
        XCTAssertTrue(UpdateVersion.isNewer("0.1.1", than: "0.1.0"))
        XCTAssertFalse(UpdateVersion.isNewer("0.1.0", than: "0.1.0"))
        XCTAssertFalse(UpdateVersion.isNewer("0.1.0", than: "0.1.1"))
        XCTAssertTrue(UpdateVersion.isNewer("0.1.10", than: "0.1.9"))
        XCTAssertTrue(UpdateVersion.isNewer("v0.2", than: "0.1.9"))
        XCTAssertFalse(UpdateVersion.isNewer("0.1.1-beta", than: "0.1.1"))
    }

    func testParseRelease() throws {
        let release = try UpdateService.parseRelease(data: releaseJSON(tag: "0.1.1"))
        XCTAssertEqual(release.version, "0.1.1")
        XCTAssertEqual(release.assetName, "MouseHover-0.1.1.dmg")
        XCTAssertEqual(release.assetURL.absoluteString, "https://example.com/MouseHover-0.1.1.dmg")

        var threw = false
        do {
            _ = try UpdateService.parseRelease(data: releaseJSON(tag: "0.1.1", assetName: "MouseHover.zip"))
        } catch let error as UpdateServiceError {
            threw = error == .noDMGAsset
        } catch { threw = false }
        XCTAssertTrue(threw)

        threw = false
        do {
            _ = try UpdateService.parseRelease(data: releaseJSON(tag: "latest"))
        } catch let error as UpdateServiceError {
            threw = error == .invalidVersion
        } catch { threw = false }
        XCTAssertTrue(threw)
    }

    func testParseReleasePrefersUniversalDMG() throws {
        let json: [String: Any] = [
            "tag_name": "0.1.1",
            "assets": [
                ["name": "MouseHover-0.1.1-arm64.dmg", "browser_download_url": "https://example.com/arm64.dmg"],
                ["name": "MouseHover-0.1.1.dmg", "browser_download_url": "https://example.com/universal.dmg"],
                ["name": "MouseHover-0.1.1-x86_64.dmg", "browser_download_url": "https://example.com/x86_64.dmg"]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: json)
        let release = try UpdateService.parseRelease(data: data)
        XCTAssertEqual(release.assetName, "MouseHover-0.1.1.dmg")
        XCTAssertEqual(release.assetURL.absoluteString, "https://example.com/universal.dmg")
    }

    func testCheckForUpdateFindsNewerRelease() {
        let service = makeService(currentVersion: "0.1.0")
        MockURLProtocol.handler = { [self] request in
            (httpResponse(200, url: request.url!), releaseJSON(tag: "0.1.1"))
        }
        var resultRelease: UpdateRelease?
        service.checkForUpdate { result in
            if case let .success(release) = result { resultRelease = release }
        }
        spin(0.4)
        XCTAssertEqual(resultRelease?.version, "0.1.1")
        XCTAssertEqual(resultRelease?.assetName, "MouseHover-0.1.1.dmg")
    }

    func testCheckForUpdateNoUpdateAndHTTPError() {
        let service = makeService(currentVersion: "0.1.1")
        MockURLProtocol.handler = { [self] request in
            (httpResponse(200, url: request.url!), releaseJSON(tag: "0.1.1"))
        }
        var called = false
        var returnedNil = false
        service.checkForUpdate { result in
            called = true
            if case let .success(release) = result, release == nil { returnedNil = true }
        }
        spin(0.4)
        XCTAssertTrue(called)
        XCTAssertTrue(returnedNil)

        MockURLProtocol.handler = { [self] request in
            (httpResponse(404, url: request.url!), Data())
        }
        var status: Int?
        service.checkForUpdate { result in
            if case let .failure(error as UpdateServiceError) = result, case let .httpStatus(code) = error {
                status = code
            }
        }
        spin(0.4)
        XCTAssertEqual(status, 404)
    }

    func testDownloadUpdateWritesFile() {
        let service = makeService()
        let release = UpdateRelease(
            version: "0.1.1",
            tagName: "0.1.1",
            assetName: "MouseHover-0.1.1.dmg",
            assetURL: URL(string: "https://example.com/MouseHover-0.1.1.dmg")!,
            notes: nil,
            htmlURL: nil
        )
        MockURLProtocol.handler = { [self] request in
            (httpResponse(200, url: request.url!), Data("fake-dmg".utf8))
        }
        var downloadedURL: URL?
        service.downloadUpdate(release) { result in
            if case let .success(url) = result { downloadedURL = url }
        }
        spin(0.5)
        XCTAssertTrue(downloadedURL != nil)
        if let url = downloadedURL {
            XCTAssertEqual(try? Data(contentsOf: url), Data("fake-dmg".utf8))
            try? FileManager.default.removeItem(at: url)
        }
    }

    func testDownloadUpdateWithProgressCallbackCompletes() {
        let service = makeService()
        let release = UpdateRelease(
            version: "0.1.1",
            tagName: "0.1.1",
            assetName: "MouseHover-0.1.1.dmg",
            assetURL: URL(string: "https://example.com/MouseHover-0.1.1.dmg")!,
            notes: nil,
            htmlURL: nil
        )
        MockURLProtocol.handler = { [self] request in
            (httpResponse(200, url: request.url!), Data("fake-dmg-progress".utf8))
        }
        var downloadedURL: URL?
        var progressValues: [Double] = []
        service.downloadUpdate(release, progress: { progressValues.append($0) }) { result in
            if case let .success(url) = result { downloadedURL = url }
        }
        spin(0.5)
        XCTAssertTrue(downloadedURL != nil)
        XCTAssertTrue(progressValues.allSatisfy { $0 >= 0 && $0 <= 1 })
        if let url = downloadedURL {
            XCTAssertEqual(try? Data(contentsOf: url), Data("fake-dmg-progress".utf8))
            try? FileManager.default.removeItem(at: url)
        }
    }

    func testInstallFailsOutsideAppBundle() {
        let service = makeService(appURL: URL(fileURLWithPath: "/tmp/not-an-app"))
        var failed = false
        service.installUpdate(fromDMG: URL(fileURLWithPath: "/tmp/nonexistent.dmg"), expectedVersion: "0.1.1", relaunchAfterInstall: false) { result in
            if case let .failure(error as UpdateServiceError) = result, error == .notRunningFromAppBundle {
                failed = true
            }
        }
        spin(0.4)
        XCTAssertTrue(failed)
    }

    func testInstallReplacesAppBundleFromDMG() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MouseHoverInstallTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let currentApp = try makeFixtureApp(at: tempRoot.appendingPathComponent("Current/MouseHover.app"), version: "0.1.0")
        let newApp = try makeFixtureApp(at: tempRoot.appendingPathComponent("Stage/MouseHover.app"), version: "0.1.1")
        let dmg = tempRoot.appendingPathComponent("MouseHover-0.1.1.dmg")
        let stageFolder = newApp.deletingLastPathComponent()
        XCTAssertEqual(run("/usr/bin/hdiutil", ["create", "-volname", "MouseHover", "-srcfolder", stageFolder.path, "-ov", "-format", "UDZO", dmg.path]).status, 0)

        let config = URLSessionConfiguration.ephemeral
        let service = UpdateService(
            session: URLSession(configuration: config),
            currentVersionProvider: { "0.1.0" },
            bundleIdentifierProvider: { "com.mousehover.test" },
            currentAppURLProvider: { currentApp }
        )
        var installed: URL?
        var failure: Error?
        service.installUpdate(fromDMG: dmg, expectedVersion: "0.1.1", relaunchAfterInstall: false) { result in
            switch result {
            case let .success(url): installed = url
            case let .failure(error): failure = error
            }
        }
        let deadline = Date().addingTimeInterval(10)
        while installed == nil && failure == nil && Date() < deadline {
            spin(0.1)
        }
        XCTAssertNil(failure)
        XCTAssertEqual(installed?.path, currentApp.path)
        let plist = NSDictionary(contentsOf: currentApp.appendingPathComponent("Contents/Info.plist"))
        XCTAssertEqual(plist?["CFBundleShortVersionString"] as? String, "0.1.1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: dmg.path))
    }

    private func makeFixtureApp(at appURL: URL, version: String) throws -> URL {
        let contents = appURL.appendingPathComponent("Contents")
        let macOS = contents.appendingPathComponent("macOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.mousehover.test",
            "CFBundleExecutable": "MouseHover",
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": version,
            "CFBundleVersion": "1"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        let executable = macOS.appendingPathComponent("MouseHover")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let sign = run("/usr/bin/codesign", ["--force", "--sign", "-", appURL.path])
        XCTAssertEqual(sign.status, 0, sign.stderr)
        return appURL
    }

    private func run(_ path: String, _ args: [String]) -> (status: Int32, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let errPipe = Pipe()
        process.standardError = errPipe
        process.standardOutput = Pipe()
        try? process.run()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(data: errData, encoding: .utf8) ?? "")
    }
}
