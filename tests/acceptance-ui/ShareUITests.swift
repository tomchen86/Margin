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

    func test_READING_7_1_sharesThePlainTextFile() throws {
        try sharesTheFile(named: "Notes.txt", contents: "Lychee orchard, in plain text\n", showing: "Lychee orchard")
    }

    func test_READING_7_1_sharesTheJSONFile() throws {
        try sharesTheFile(named: "Data.json", contents: "{\"fruit\": \"Guava grove\"}\n", showing: "Guava grove")
    }

    func test_READING_7_1_sharesTheYAMLFile() throws {
        try sharesTheFile(named: "Config.yaml", contents: "fruit: Papaya patch\n", showing: "Papaya patch")
    }

    func test_READING_7_1_sharesTheXMLFile() throws {
        try sharesTheFile(
            named: "Feed.xml", contents: "<?xml version=\"1.0\"?>\n<fruit>Quince row</fruit>\n", showing: "Quince row")
    }

    /// Opens `name`, chooses Share, and checks that the share sheet holds the file itself: its name and
    /// its size in bytes, which a rendering of it would not have.
    private func sharesTheFile(
        named name: String, contents: String, showing text: String, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let browser = try DocumentBrowser.files([name: contents])
        browser.launchOpening(name)
        XCTAssertTrue(browser.readerShows(text), "the reader shows \(name)", file: file, line: line)
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "the More menu offers Share", file: file, line: line)
        share.tap()
        browser.assertSharing(
            named: String(name.prefix { $0 != "." }), size: Data(contents.utf8).count, file: file, line: line)
    }
}
