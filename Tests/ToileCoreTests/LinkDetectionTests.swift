import XCTest
@testable import ToileCore

final class LinkDetectionTests: XCTestCase {

    func testRecognisesAFullURL() {
        let url = LinkDetection.normalizedURL(from: "https://www.youtube.com/watch?v=Dqu_sGtaNfc")
        XCTAssertEqual(url?.absoluteString, "https://www.youtube.com/watch?v=Dqu_sGtaNfc")
    }

    func testAddsTheMissingScheme() {
        XCTAssertEqual(LinkDetection.normalizedURL(from: "youtube.com/watch?v=abc")?.absoluteString,
                       "https://youtube.com/watch?v=abc")
        XCTAssertEqual(LinkDetection.normalizedURL(from: "example.com")?.absoluteString,
                       "https://example.com")
    }

    func testTrimsSurroundingWhitespace() {
        XCTAssertNotNil(LinkDetection.normalizedURL(from: "  https://example.com \n"))
    }

    /// Prose that mentions a site is not a link — only a bare address counts.
    func testProseIsNotALink() {
        for text in ["hello world",
                     "I like example.com a lot",
                     "see https://example.com for details",
                     "example",
                     "",
                     "   ",
                     ".",
                     "...",
                     "a.",
                     "Measure the bust at the fullest point."] {
            XCTAssertNil(LinkDetection.normalizedURL(from: text), "should not be a link: \(text)")
            XCTAssertFalse(LinkDetection.isSingleURL(text), "should not be a link: \(text)")
        }
    }

    func testVideoLinksAreRecognised() {
        for text in ["https://www.youtube.com/watch?v=Dqu_sGtaNfc",
                     "https://youtu.be/Dqu_sGtaNfc",
                     "https://vimeo.com/123456",
                     "https://example.com/clip.mp4"] {
            let url = LinkDetection.normalizedURL(from: text)!
            XCTAssertTrue(LinkDetection.looksLikeVideo(url), "should be a video: \(text)")
        }
    }

    func testArticleLinksAreNotVideos() {
        for text in ["https://example.com/an-article",
                     "https://www.vogue.com/article/something"] {
            let url = LinkDetection.normalizedURL(from: text)!
            XCTAssertFalse(LinkDetection.looksLikeVideo(url), "should not be a video: \(text)")
        }
    }

    func testYouTubeVideoIDInBothURLShapes() {
        let watch = URL(string: "https://www.youtube.com/watch?v=Dqu_sGtaNfc")!
        let short = URL(string: "https://youtu.be/Dqu_sGtaNfc")!
        XCTAssertEqual(LinkDetection.youTubeVideoID(in: watch), "Dqu_sGtaNfc")
        XCTAssertEqual(LinkDetection.youTubeVideoID(in: short), "Dqu_sGtaNfc")
        XCTAssertNil(LinkDetection.youTubeVideoID(in: URL(string: "https://example.com/x")!))
    }

    func testSuggestedTitles() {
        let yt = URL(string: "https://www.youtube.com/watch?v=Dqu_sGtaNfc")!
        XCTAssertEqual(LinkDetection.suggestedTitle(for: yt), "YouTube video (Dqu_sGtaNfc)")

        let article = URL(string: "https://example.com/invisible-zipper-tutorial")!
        XCTAssertEqual(LinkDetection.suggestedTitle(for: article), "invisible zipper tutorial — example.com")

        let bare = URL(string: "https://example.com")!
        XCTAssertEqual(LinkDetection.suggestedTitle(for: bare), "example.com")
    }
}

extension LinkDetectionTests {

    private func embed(_ text: String) -> String? {
        guard let url = LinkDetection.normalizedURL(from: text) else { return nil }
        return LinkDetection.embedURL(for: url)?.absoluteString
    }

    func testYouTubeLinksProduceTheOfficialEmbedPlayer() {
        for text in ["https://www.youtube.com/watch?v=Dqu_sGtaNfc",
                     "https://youtu.be/Dqu_sGtaNfc",
                     "https://www.youtube.com/shorts/Dqu_sGtaNfc",
                     "https://www.youtube.com/embed/Dqu_sGtaNfc"] {
            let result = embed(text)
            XCTAssertNotNil(result, "no embed for \(text)")
            XCTAssertTrue(result!.hasPrefix("https://www.youtube.com/embed/Dqu_sGtaNfc"),
                          "wrong embed for \(text): \(result!)")
        }
    }

    func testYouTubeEmbedsDoNotTrailIntoOtherPeoplesVideos() {
        let result = embed("https://youtu.be/Dqu_sGtaNfc")!
        XCTAssertTrue(result.contains("rel=0"))
    }

    func testVimeoLinksProduceAPlayer() {
        XCTAssertEqual(embed("https://vimeo.com/123456789"),
                       "https://player.vimeo.com/video/123456789")
    }

    func testOtherLinksAreNotEmbeddable() {
        for text in ["https://example.com/an-article",
                     "https://www.vogue.com/article/something",
                     "https://example.com/clip.mp4"] {
            let url = LinkDetection.normalizedURL(from: text)!
            XCTAssertFalse(LinkDetection.isEmbeddable(url), "should not embed \(text)")
        }
    }

    func testTimestampsAndExtraQueryPartsDoNotBreakTheID() {
        XCTAssertTrue(embed("https://www.youtube.com/watch?v=Dqu_sGtaNfc&t=42s")!
            .hasPrefix("https://www.youtube.com/embed/Dqu_sGtaNfc"))
    }
}
