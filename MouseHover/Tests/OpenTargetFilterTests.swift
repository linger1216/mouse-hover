import XCTest
@testable import MouseHover

final class OpenTargetFilterTests: XCTestCase {
    private func file(_ path: String = "/tmp/a.pdf") -> HoverTarget {
        HoverTarget(path: path, isDirectory: false)
    }

    private func folder(_ path: String = "/tmp/Dir") -> HoverTarget {
        HoverTarget(path: path, isDirectory: true)
    }

    private func other() -> HoverTarget {
        HoverTarget(path: "", isDirectory: false, kind: .other, identifier: "other:test")
    }

    private func inactiveWindow() -> HoverTarget {
        HoverTarget(path: "", isDirectory: false, kind: .inactiveWindow, identifier: "window:test")
    }

    func testFilesAndFoldersIndependentCheckboxes() {
        var options = OpenTargetOptions()
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: file(), options: options))
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: folder(), options: options))

        options.openFiles = false
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: file(), options: options))
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: folder(), options: options))

        options.openFiles = true
        options.openFolders = false
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: file(), options: options))
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: folder(), options: options))

        options.openFiles = false
        options.openFolders = false
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: file(), options: options))
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: folder(), options: options))
    }

    func testOtherElementsCheckbox() {
        var options = OpenTargetOptions()
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: other(), options: options))
        options.openOtherElements = false
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: other(), options: options))
    }

    func testInactiveWindowCheckbox() {
        var options = OpenTargetOptions()
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: inactiveWindow(), options: options))
        options.activateInactiveWindow = true
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: inactiveWindow(), options: options))
    }

    func testEmptyExtensionsMatchesAllFiles() {
        var options = OpenTargetOptions()
        options.openFiles = true
        options.fileExtensions = []
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: file("/tmp/a.pdf"), options: options))
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: file("/tmp/a.txt"), options: options))
    }

    func testMultipleExtensionsCaseAndDotInsensitive() {
        let extensions = OpenTargetFilter.normalize([".PDF", " docx ", "XLSX", "pdf"])
        XCTAssertEqual(extensions, ["pdf", "docx", "xlsx"])
        var options = OpenTargetOptions()
        options.fileExtensions = extensions
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: file("/tmp/a.pdf"), options: options))
        options.fileExtensions = [".pdf"]
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: file("/tmp/a.PDF"), options: options))
        options.fileExtensions = ["DOCX"]
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: file("/tmp/a.Docx"), options: options))
    }

    func testNonMatchingExtensionRejected() {
        var options = OpenTargetOptions()
        options.fileExtensions = ["pdf", "docx"]
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: file("/tmp/a.txt"), options: options))
        XCTAssertFalse(OpenTargetFilter.shouldOpen(target: file("/tmp/README"), options: options))
    }

    func testFolderIgnoresExtensionFilter() {
        var options = OpenTargetOptions()
        options.openFolders = true
        options.fileExtensions = ["pdf"]
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: folder(), options: options))
    }

    func testOtherElementsUnaffectedByFileExtensionFilter() {
        var options = OpenTargetOptions()
        options.openOtherElements = true
        options.openFiles = false
        options.openFolders = false
        options.fileExtensions = ["pdf"]
        XCTAssertTrue(OpenTargetFilter.shouldOpen(target: other(), options: options))
    }

    func testParseExtensionsFromText() {
        XCTAssertEqual(OpenTargetFilter.parseExtensions(from: "pdf, .DOCX  xlsx，pdf、PPT"), ["pdf", "docx", "xlsx", "ppt"])
        XCTAssertEqual(OpenTargetFilter.parseExtensions(from: "  , . , "), [])
        XCTAssertEqual(OpenTargetFilter.parseExtensions(from: "pdf"), ["pdf"])
    }
}
