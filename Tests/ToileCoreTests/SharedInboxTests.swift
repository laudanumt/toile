import XCTest
@testable import ToileCore

final class SharedInboxTests: XCTestCase {

    private func tempFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    func testLinksAndFilesComeBackInOrderAndClearAway() throws {
        let folder = tempFolder()
        try SharedInbox.add(link: URL(string: "https://youtu.be/abc")!, title: "  Sleeve cap tutorial ", in: folder)
        let pdf = FileManager.default.temporaryDirectory.appendingPathComponent("Dart manipulation.pdf")
        try Data("%PDF-1.4".utf8).write(to: pdf)
        try SharedInbox.add(file: pdf, in: folder)

        let waiting = SharedInbox.pending(in: folder)
        XCTAssertEqual(waiting.map(\.entry.kind), [.link, .file])
        XCTAssertEqual(waiting[0].entry.title, "Sleeve cap tutorial")
        XCTAssertEqual(waiting[1].file?.lastPathComponent, "Dart manipulation.pdf")
        XCTAssertTrue(FileManager.default.fileExists(atPath: waiting[1].file!.path))

        for item in waiting { SharedInbox.remove(item.entry, in: folder) }
        XCTAssertTrue(SharedInbox.pending(in: folder).isEmpty)
    }

    func testFilingLinks() {
        let item = ReadLaterItem(title: "youtu.be", urlString: "https://youtu.be/abc")
        XCTAssertEqual(item.place, .readLater, "links saved before the Inbox were in To Read & Watch")
        item.file(in: .inbox)
        XCTAssertEqual(item.place, .inbox)
        item.file(in: .tutorials)
        XCTAssertEqual(item.kind, .video, "a link filed under Tutorials is something to watch")
    }

    func testPlaceholderTitlesWantAHeadline() {
        let url = URL(string: "https://www.vogue.com/article/how-to-drape")!
        let item = ReadLaterItem(title: LinkDetection.suggestedTitle(for: url), urlString: url.absoluteString)
        XCTAssertTrue(item.needsHeadline)
        item.title = "How to Drape Like a Couturier"
        XCTAssertFalse(item.needsHeadline, "a real title is kept")
    }
}
