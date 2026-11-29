import XCTest

/// docs/specs/links/spec.md, through the app's interface.
@MainActor
final class LinksUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Leaving Margin

    func test_LINKS_1_1_handsWebLinksToTheBrowser() throws {
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [the web](https://margin.invalid/page)\n"])
        tapLink("the web", in: browser)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30), "the default browser opens")
        browser.app.activate()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader stays on the document")
    }

    func test_LINKS_1_1_handsOtherAppsAddressesToTheSystem() throws {
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [a message](sms:5551234)\n"])
        tapLink("a message", in: browser)
        let messages = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        XCTAssertTrue(messages.wait(for: .runningForeground, timeout: 30), "Messages opens")
    }

    func test_LINKS_2_1_keepsWebFramesInThePage() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard\n\n<iframe src=\"https://margin.invalid/embed\"></iframe>\n"
        ])
        assertTheBrowserStaysClosed(in: browser)
    }

    func test_LINKS_2_1_keepsAnHTMLDocumentsWebFramesInThePage() throws {
        let browser = try DocumentBrowser.files([
            "Page.html": "<!doctype html><title>Page</title><p>Kumquat orchard</p>\n"
                + #"<iframe src="https://margin.invalid/embed"></iframe>"# + "\n"
                + #"<iframe src="http://margin.invalid/embed"></iframe>"# + "\n"
        ])
        browser.launchOpening("Page.html")
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        assertTheBrowserStaysClosed(in: browser)
    }

    // MARK: Documents

    func test_LINKS_3_1_opensALinkedMarkdownFileAndGoesBack() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the other one](Other.md)\n",
            "Other.md": "# Other\n\nMango orchard\n",
        ])
        XCTAssertFalse(goBack(in: browser).exists, "no Go Back on the first page")
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the reader shows Other.md")
        assertTitle("Other", in: browser)
        XCTAssertTrue(goBack(in: browser).waitForExistence(timeout: 10), "Go Back appears")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "back on Notes.md")
        assertTitle("Notes", in: browser)
        assertNoGoBack(in: browser)
    }

    func test_LINKS_3_1_opensALinkedHTMLFileAndGoesBack() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the page](Page.html)\n",
            "Page.html": "<!doctype html><title>Kumquats</title><p>Kumquat orchard</p>\n"
                + #"<script>document.body.append("Pom" + "elo")</script>"# + "\n",
        ])
        tapLink("the page", in: browser)
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        XCTAssertTrue(browser.readerShows("Pomelo"), "as an HTML document, whose script runs")
        assertTitle("Page", in: browser)
        XCTAssertTrue(goBack(in: browser).waitForExistence(timeout: 10), "Go Back appears")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "back on Notes.md")
        assertNoGoBack(in: browser)
    }

    // MARK: Headings

    func test_LINKS_4_1_scrollsToAHeadingOnThePage() throws {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let browser = try openNotes([
            "Notes.md":
                "# Notes\n\nLychee orchard: [Jump to later](#later)\n\n\(filler)\n\n## Later\n\n\(filler)\n"
        ])
        tapLink("Jump to later", in: browser)
        try assertBelowTheToolbar("Later", in: browser)
    }

    func test_LINKS_4_1_scrollsToAHeadingInAnotherDocument() throws {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [deep down](Other.md#deep)\n",
            "Other.md": "# Other\n\n\(filler)\n\n## Deep\n\n\(filler)\n",
        ])
        tapLink("deep down", in: browser)
        try assertBelowTheToolbar("Deep", in: browser)
        assertTitle("Other", in: browser)
    }

    // MARK: Other files

    func test_LINKS_5_1_showsTextImagesAndOtherFiles() throws {
        let browser = try DocumentBrowser.files([
            "Notes.md": Data(
                ("# Notes\n\nLychee orchard: [the text](notes.txt), [the data](data.json), [the photo](photo.png), "
                    + "[the archive](archive.zip)\n").utf8),
            "notes.txt": Data("Plain papaya notes".utf8),
            "data.json": Data(#"{"fruit": "Guava grove"}"#.utf8),
            "photo.png": DocumentBrowser.photo(),
            "archive.zip": Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)),
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"))
        tapLink("the text", in: browser)
        XCTAssertTrue(browser.readerShows("Plain papaya notes"), "a text file shows as its text")
        goBack(in: browser).tap()
        tapLink("the data", in: browser)
        XCTAssertTrue(browser.readerShows(#""fruit": "Guava grove""#), "a JSON file shows as its text")
        goBack(in: browser).tap()
        tapLink("the photo", in: browser)
        let image = browser.app.webViews.images.firstMatch
        let shown = NSPredicate { _, _ in image.exists && image.frame.width >= 150 }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 30), .completed,
            "an image shows as WebKit shows it")
        goBack(in: browser).tap()
        tapLink("the archive", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t show “archive.zip”."), "any other file gets a message")
        XCTAssertTrue(goBack(in: browser).waitForExistence(timeout: 10), "with Go Back")
    }

    func test_LINKS_5_1_showsALinkedSVGAsAnImage() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the drawing](diagram.svg)\n",
            "diagram.svg": #"<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100" role="img" "#
                + #"aria-label="diagram"><rect width="200" height="100" fill="orange"/></svg>"# + "\n",
        ])
        tapLink("the drawing", in: browser)
        // Without a viewport tag of its own, WebKit lays the drawing out at a desktop width and scales
        // it down to the page, so it is narrower than its 200 points.
        let image = browser.app.webViews.images["diagram"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 30), "the SVG file shows as an image")
        XCTAssertFalse(browser.readerShows("<svg", timeout: 1), "not as its XML")
    }

    func test_LINKS_6_1_saysWhenALinkedFileIsMissing() throws {
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [nothing](missing.md)\n"])
        tapLink("nothing", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t find “missing.md”."), "the reader says the file is missing")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to the document")
    }

    // MARK: Out of reach

    func test_LINKS_7_1_offersAccessThenOpensALinkOutOfReach() throws {
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Trip.md": Data("# Trip\n\nLychee orchard: [day one](<../Days/Day 1.md>)\n".utf8),
                "Trips/Days/Day 1.md": Data("# Day 1\n\nMango orchard\n".utf8),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"))
        tapLink("day one", in: browser)
        let offer = browser.accessOffer(naming: "Trips")
        XCTAssertTrue(offer.waitForExistence(timeout: 30), "the reader offers access to Trips")
        offer.tap()
        let open = browser.app.navigationBars.containing(.button, identifier: "Open").firstMatch.buttons["Open"]
        XCTAssertTrue(open.waitForExistence(timeout: 30), "the folder picker opens")
        open.tap()
        XCTAssertTrue(browser.readerShows("Mango orchard"), "once granted, the reader shows Day 1.md")
    }

    // MARK: Commands

    func test_LINKS_8_1_sharesThePageShown() throws {
        let other = "# Other\n\nMango **orchard**\n"
        let browser = try followToOther(other)
        choose("Share", in: browser)
        let sheet = browser.app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 30), "the share sheet opens")
        // The sheet can show a placeholder first and its item's name and size only later, after more
        // than 20 s the first time after a fresh install, so the test waits for the captions, as
        // ShareUITests does.
        let title = sheet.descendants(matching: .any)["LP.CaptionBar.TopCaption"].firstMatch
        let detail = sheet.descendants(matching: .any)["LP.CaptionBar.BottomCaption"].firstMatch
        let size = Data(other.utf8).count
        let named = NSPredicate { _, _ in title.exists && title.label == "Other" }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: named, object: nil)], timeout: 60), .completed,
            "Share offers the page shown, Other, not \(Self.text(of: title))")
        let sized = NSPredicate { _, _ in
            detail.exists && detail.label.range(of: "\\b\(size) byte", options: .regularExpression) != nil
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: sized, object: nil)], timeout: 60), .completed,
            "with Other.md's size, \(size) bytes, not \(Self.text(of: detail))")
    }

    func test_LINKS_8_1_showsTheSourceOfThePageShown() throws {
        let browser = try followToOther("# Other\n\nMango **orchard**\n")
        choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("Mango **orchard**"), "the source is Other.md's")
    }

    func test_LINKS_11_1_offersNoShareOrSourceOnAMessage() throws {
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [nothing](missing.md)\n"])
        tapLink("nothing", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t find “missing.md”."), "the reader says the file is missing")
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu")
        more.tap()
        XCTAssertTrue(browser.app.buttons["Find"].waitForExistence(timeout: 5), "the More menu offers Find")
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertFalse(share.exists, "no Share, since the page shows no file")
        XCTAssertFalse(browser.app.buttons["View Source"].exists, "no View Source")
    }

    /// Opens Notes.md and follows its link to Other.md, which holds `other`.
    private func followToOther(_ other: String, file: StaticString = #filePath, line: UInt = #line) throws
        -> DocumentBrowser
    {
        let browser = try openNotes(
            ["Notes.md": "# Notes\n\nLychee orchard: [the other one](Other.md)\n", "Other.md": other], file: file,
            line: line)
        tapLink("the other one", in: browser, file: file, line: line)
        XCTAssertTrue(browser.readerShows("Mango"), "the reader shows Other.md", file: file, line: line)
        return browser
    }

    // MARK: Helpers

    private func openNotes(_ files: [String: String], file: StaticString = #filePath, line: UInt = #line) throws
        -> DocumentBrowser
    {
        let browser = try DocumentBrowser.files(files)
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md", file: file, line: line)
        return browser
    }

    private func tapLink(
        _ text: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let link = browser.app.webViews.links[text].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 30), "the page has the link \(text)", file: file, line: line)
        link.tap()
    }

    private func assertTheBrowserStaysClosed(
        in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertFalse(
            safari.wait(for: .runningForeground, timeout: 5), "the browser does not open", file: file, line: line)
        XCTAssertEqual(browser.app.state, .runningForeground, "Margin stays", file: file, line: line)
    }

    /// What a caption of the share sheet says, for a failure message.
    private static func text(of caption: XCUIElement) -> String {
        caption.exists ? "“\(caption.label)”" : "no caption"
    }

    private func goBack(in browser: DocumentBrowser) -> XCUIElement {
        browser.app.buttons["Go Back"].firstMatch
    }

    /// Checks that `Go Back` is gone within 10 s, as on the first page.
    private func assertNoGoBack(in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line) {
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: goBack(in: browser))], timeout: 10),
            .completed, "no Go Back on the first page", file: file, line: line)
    }

    /// Checks that the navigation bar names `name` exactly: an element labelled `name`, or
    /// DocumentGroup's title button, labelled `name, Actions Menu`. `Other.md` and a page's own
    /// `<title>` do not count.
    private func assertTitle(
        _ name: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let title = browser.app.navigationBars.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the title names \(name)", file: file, line: line)
    }

    private func assertBelowTheToolbar(
        _ heading: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let element = browser.app.webViews.staticTexts[heading].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 30), "the page shows \(heading)", file: file, line: line)
        let toolbar = browser.app.navigationBars.firstMatch
        let placed = NSPredicate { _, _ in
            element.frame.minY >= toolbar.frame.maxY - 1 && element.frame.minY <= toolbar.frame.maxY + 100
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: placed, object: nil)], timeout: 10), .completed,
            "\(heading) is just below the toolbar: \(element.frame), toolbar \(toolbar.frame)", file: file, line: line)
    }

    private func choose(_ item: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line)
    {
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let button = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", item)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the More menu offers \(item)", file: file, line: line)
        button.tap()
    }
}
