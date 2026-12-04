import XCTest
@testable import ToileCore

final class StorageTests: XCTestCase {

    private var tempRoot: URL!
    private var store: LibraryStore!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ToileTests-\(UUID().uuidString)", isDirectory: true)
        store = try LibraryStore(root: tempRoot)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    func testFoldersAreCreated() {
        for url in [store.originalsURL, store.mediaURL, store.exportsURL] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "missing \(url.lastPathComponent)")
        }
    }

    /// The whole point of the layout: deleting the file you imported from must not
    /// touch the library's copy.
    func testImportLeavesTheSourceAloneAndSurvivesItsDeletion() throws {
        let source = tempRoot.appendingPathComponent("handout.txt")
        try "dart manipulation".write(to: source, atomically: true, encoding: .utf8)

        let imported = try store.importFile(at: source)

        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "the source is copied, never moved")
        try FileManager.default.removeItem(at: source)

        let copy = store.url(forRelativePath: imported.relativePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "dart manipulation")
        XCTAssertEqual(imported.originalFilename, "handout.txt")
    }

    func testTwoFilesOfTheSameNameDoNotCollide() throws {
        let a = tempRoot.appendingPathComponent("a").appendingPathComponent("notes.txt")
        let b = tempRoot.appendingPathComponent("b").appendingPathComponent("notes.txt")
        for (url, body) in [(a, "first"), (b, "second")] {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try body.write(to: url, atomically: true, encoding: .utf8)
        }
        let one = try store.importFile(at: a)
        let two = try store.importFile(at: b)

        XCTAssertNotEqual(one.relativePath, two.relativePath)
        XCTAssertEqual(try String(contentsOf: store.url(forRelativePath: one.relativePath), encoding: .utf8), "first")
        XCTAssertEqual(try String(contentsOf: store.url(forRelativePath: two.relativePath), encoding: .utf8), "second")
    }

    func testWritingIntoOriginalsIsRefused() throws {
        XCTAssertThrowsError(try store.write(Data("x".utf8), toRelativePath: "Originals/2026/12/thing.txt"))
        XCTAssertThrowsError(try store.assertWritable("Originals"))
        XCTAssertNoThrow(try store.assertWritable("Media/thumb.png"))
        XCTAssertNoThrow(try store.write(Data("x".utf8), toRelativePath: "Exports/draft.pdf"))
    }

    func testRelativePathRoundTrip() throws {
        let url = store.url(forRelativePath: "Media/sub/file.png")
        XCTAssertEqual(store.relativePath(for: url), "Media/sub/file.png")
        XCTAssertNil(store.relativePath(for: URL(fileURLWithPath: "/etc/hosts")))
    }

    func testFilenameSanitising() {
        XCTAssertEqual(LibraryStore.sanitize("bodice/block:draft.pdf"), "bodice-block-draft.pdf")
        XCTAssertEqual(LibraryStore.sanitize("   "), "file")
    }
}
