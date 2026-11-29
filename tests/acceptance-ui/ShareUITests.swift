import XCTest

/// docs/specs/reading/spec.md, sharing, through the app's interface.
@MainActor
final class ShareUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func test_READING_7_1_sharesTheMarkdownFile() throws {
        try sharesTheFile(named: "Notes.md", contents: "# Notes\n\nLychee orchard\n", showing: "Lychee orchard")
    }

    func test_READING_7_1_sharesTheHTMLFile() throws {
        try sharesTheFile(
            named: "Page.html", contents: "<!doctype html><title>Page</title><p>Kumquat orchard</p>\n",
            showing: "Kumquat orchard")
    }

    /// Opens `name`, chooses Share, and checks that the share sheet holds the file itself: its name and
    /// its size in bytes, which a rendering of it would not have.
    private func sharesTheFile(
        named name: String, contents: String, showing text: String, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let browser = try DocumentBrowser.files([name: contents])
        browser.launchOpening(name)
        let base = String(name.prefix { $0 != "." })
        XCTAssertTrue(browser.readerShows(text), "the reader shows \(name)", file: file, line: line)
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "the More menu offers Share", file: file, line: line)
        share.tap()
        let sheet = browser.app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 30), "the system share sheet opens", file: file, line: line)
        // The sheet can open with a placeholder, the file's name with its extension and no size, and
        // show its item's name and size only later: after more than 20 s the first time after a fresh
        // install. So the test waits for the captions themselves.
        let title = sheet.descendants(matching: .any)["LP.CaptionBar.TopCaption"].firstMatch
        let detail = sheet.descendants(matching: .any)["LP.CaptionBar.BottomCaption"].firstMatch
        let size = Data(contents.utf8).count
        let named = NSPredicate { _, _ in title.exists && title.label == base }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: named, object: nil)], timeout: 60), .completed,
            "the share sheet names its item, \(base), not \(Self.text(of: title))", file: file, line: line)
        let sized = NSPredicate { _, _ in
            detail.exists && detail.label.range(of: "\\b\(size) byte", options: .regularExpression) != nil
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: sized, object: nil)], timeout: 60), .completed,
            "it shows the file's size, \(size) bytes, not \(Self.text(of: detail))", file: file, line: line)
    }

    /// What a caption of the share sheet says, for a failure message.
    private static func text(of caption: XCUIElement) -> String {
        caption.exists ? "“\(caption.label)”" : "no caption"
    }
}
