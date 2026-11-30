import XCTest

/// docs/specs/view-in-margin/spec.md, through the share sheet of Margin's document browser and of
/// the Files app.
@MainActor
final class ViewInMarginUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Where it is offered

    func test_VIEW_1_1_isOfferedForMarkdownHTMLAndText() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n", "Lychee.markdown": "# Lychee\n", "Page.html": "<p>Kumquat</p>\n",
            "Plain.txt": "Papaya\n", "Data.json": #"{"fruit": "Guava"}"#,
        ])
        for name in ["Notes", "Lychee", "Page", "Plain", "Data"] {
            browser.share(name)
            XCTAssertTrue(browser.offersViewInMargin(), "the share sheet offers View in Margin for \(name)")
            browser.closeShareSheet()
        }
    }

    func test_VIEW_1_1_isOfferedInFiles() throws {
        let files = try DocumentBrowser.filesApp(with: ["Notes.md": Data("# Notes\n".utf8)])
        files.shareSelected(["Notes"])
        XCTAssertTrue(files.offersViewInMargin(), "Files' share sheet offers View in Margin")
    }

    func test_VIEW_2_1_isNotOfferedForAnImageOrTOML() throws {
        let browser = try DocumentBrowser.launch(with: [
            "photo.png": DocumentBrowser.photo(), "Settings.toml": Data("fruit = \"lychee\"\n".utf8),
        ])
        for name in ["photo", "Settings"] {
            browser.share(name)
            XCTAssertFalse(browser.offersViewInMargin(), "no View in Margin for \(name)")
            browser.closeShareSheet()
        }
    }

    func test_VIEW_2_1_isNotOfferedForTwoDocuments() throws {
        let files = try DocumentBrowser.filesApp(with: [
            "Notes.md": Data("# Notes\n".utf8), "Other.md": Data("# Other\n".utf8),
        ])
        files.shareSelected(["Notes", "Other"])
        XCTAssertFalse(files.offersViewInMargin(), "no View in Margin for two files at once")
    }

    // MARK: The sheet

    func test_VIEW_4_1_showsMarkdownRendered() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Lychee Title\n\nSome *emphasis* here.\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee Title"), "the sheet shows the heading")
        XCTAssertTrue(sheet.shows("emphasis"), "and the paragraph")
        let markup = browser.app.webViews.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '#' OR label CONTAINS '*'"))
        XCTAssertEqual(markup.count, 0, "no # or * on the page: \(markup.allElementsBoundByIndex.map(\.label))")
    }

    func test_VIEW_4_1_showsHTMLAsWritten() throws {
        let html = """
            <!doctype html><title>Kumquats</title><p>Kumquat orchard</p>
            <script>document.body.append("Pom" + "elo")</script>
            """
        let browser = try DocumentBrowser.launch(with: ["Page.html": html])
        let sheet = browser.view("Page", titled: "Page")
        XCTAssertTrue(sheet.shows("Pomelo"), "the page's script runs")
        let kumquats = browser.app.navigationBars.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Kumquats'"))
        XCTAssertEqual(kumquats.count, 0, "the title names the file, not the page's own <title>")
    }

    func test_VIEW_4_1_showsPlainTextAsWritten() throws {
        let text = "<b>bold</b> &amp; **stars**"
        let browser = try DocumentBrowser.launch(with: ["Notes.txt": text + "\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        let exact = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
        XCTAssertTrue(exact.waitForExistence(timeout: 30), "the sheet shows \(text) as typed")
        XCTAssertTrue(sheet.toolbar.exists)
    }

    func test_VIEW_4_1_decodesBig5() throws {
        let big5 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue)))
        let contents = try XCTUnwrap("# 天氣\n\n今天很好\n".data(using: big5))
        let browser = try DocumentBrowser.launch(with: ["筆記.md": contents])
        let sheet = browser.view("筆記", titled: "筆記")
        XCTAssertTrue(sheet.shows("天氣"), "the sheet decodes the Big5 heading")
        XCTAssertTrue(sheet.shows("今天很好"), "and the paragraph")
    }

    func test_VIEW_6_1_doneReturnsToFilesAndLeavesTheFile() throws {
        let files = try DocumentBrowser.filesApp(with: ["Notes.md": Data("# Notes\n\nLychee orchard\n".utf8)])
        let before = try files.snapshot()
        files.shareSelected(["Notes"])
        let sheet = files.chooseViewInMargin(titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"), "the sheet shows the document")
        sheet.done()
        XCTAssertEqual(files.app.state, .runningForeground, "Files stays")
        XCTAssertTrue(files.cell("Notes").isHittable, "Files shows the folder again")
        XCTAssertEqual(try files.snapshot(), before, "the folder holds the same files, unchanged")
    }

    func test_VIEW_7_1_findsOnThePage() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n\nLychee orchard.\n\nA Lychee tree.\n\nLychee season.\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"))
        sheet.choose("Find")
        let field = browser.app.searchFields["find.searchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the system find bar opens")
        field.typeText("Lychee")
        let result = browser.app.staticTexts["find.resultLabel"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10), "the find bar reports its matches")
        let counted = NSPredicate(format: "label == '1 of 3'")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: counted, object: result)], timeout: 10),
            .completed, "the find bar shows 1 of 3, not \(result.label)")
    }

    func test_VIEW_8_1_showsTheSourceAndSwitchesBack() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Lychee Title\n\nSome **bold** words.\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee Title"))
        sheet.choose("View Source")
        XCTAssertTrue(sheet.shows("# Lychee Title"), "the source shows the heading as typed")
        XCTAssertTrue(sheet.shows("**bold**"), "and the bold text as typed")
        sheet.choose("View Rendered")
        let gone = NSPredicate(format: "count == 0")
        let source = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS '**bold**'"))
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: source)], timeout: 30), .completed,
            "the rendered page is back")
        XCTAssertTrue(sheet.shows("Lychee Title"))
    }

    func test_VIEW_9_1_goesToAHeadingFromContents() throws {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Lychees\n\n\(filler)\n\n## Limes\n\n\(filler)\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Paragraph 1 of"))
        let contents = sheet.button("Contents")
        XCTAssertTrue(contents.waitForExistence(timeout: 10), "the sheet offers Contents")
        contents.tap()
        let lychees = browser.app.buttons["Lychees"].firstMatch
        let limes = browser.app.buttons["Limes"].firstMatch
        XCTAssertTrue(lychees.waitForExistence(timeout: 10), "the list shows Lychees")
        XCTAssertTrue(limes.exists, "and Limes")
        limes.tap()
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: lychees)], timeout: 10),
            .completed, "the list closes")
        assertBelowTheToolbar("Limes", of: sheet)
    }

    func test_VIEW_9_1_offersNoContentsForPlainText() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.txt": "# Not a heading\n\nLychee orchard\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"))
        XCTAssertFalse(sheet.button("Contents").exists, "no Contents for plain text")
    }

    func test_VIEW_10_1_offersFindAndSourceButNoShare() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Notes\n\nLychee orchard\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"))
        sheet.openMore()
        XCTAssertTrue(browser.app.buttons["View Source"].exists, "the More menu offers View Source")
        assertNothingLeavesTheSheet(in: browser)
    }

    func test_VIEW_10_1_offersOnlyFindForPlainText() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.txt": "Lychee orchard\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"))
        sheet.openMore()
        XCTAssertFalse(browser.app.buttons["View Source"].exists, "no View Source for plain text")
        assertNothingLeavesTheSheet(in: browser)
    }

    // MARK: What the sheet loads

    func test_VIEW_11_1_loadsNoImageBesideAMarkdownDocument() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": Data("# Notes\n\nLychee orchard\n\n![photo](photo.png)\n".utf8),
            "photo.png": DocumentBrowser.photo(),
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"), "the sheet shows the document")
        XCTAssertFalse(browser.readerShowsImage("photo", timeout: 10), "but not the image beside it")
        XCTAssertFalse(browser.anyAccessOffer.exists, "and offers no folder access")
    }

    func test_VIEW_11_1_loadsNoImageBesideAnHTMLDocument() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Page.html": Data(#"<!doctype html><p>Kumquat orchard</p><img src="photo.png" alt="photo">"#.utf8),
            "photo.png": DocumentBrowser.photo(),
        ])
        let sheet = browser.view("Page", titled: "Page")
        XCTAssertTrue(sheet.shows("Kumquat orchard"), "the sheet shows the page")
        XCTAssertFalse(browser.readerShowsImage("photo", timeout: 10), "but not the image beside it")
        XCTAssertFalse(browser.anyAccessOffer.exists, "and offers no folder access")
    }

    // MARK: Links

    func test_VIEW_12_1_scrollsToAHeadingOnThePage() throws {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n\nLychee orchard: [Jump to later](#later)\n\n\(filler)\n\n## Later\n\n\(filler)\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        tapLink("Jump to later", in: browser)
        assertBelowTheToolbar("Later", of: sheet)
    }

    func test_VIEW_12_1_staysOnThePageForALinkToAFile() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n\nLychee orchard: [Other](Other.md)\n", "Other.md": "# Other\n\nMango orchard\n",
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        tapLink("Other", in: browser)
        XCTAssertFalse(sheet.shows("Mango orchard", timeout: 5), "the sheet does not show Other.md")
        XCTAssertTrue(sheet.shows("Lychee orchard", timeout: 1), "it still shows the document")
        XCTAssertTrue(sheet.toolbar.exists, "still titled Notes")
        XCTAssertFalse(browser.app.buttons["Go Back"].exists, "with no Go Back")
    }

    func test_VIEW_12_1_staysOnThePageForAWebLink() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n\nLychee orchard: [Web](https://margin.invalid/page)\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        tapLink("Web", in: browser)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertFalse(safari.wait(for: .runningForeground, timeout: 5), "the browser does not open")
        XCTAssertEqual(browser.app.state, .runningForeground, "Margin's browser stays")
        XCTAssertTrue(sheet.shows("Lychee orchard", timeout: 1), "the sheet still shows the document")
        XCTAssertTrue(sheet.toolbar.exists, "still titled Notes")
    }

    // MARK: A file gone

    func test_VIEW_13_1_saysWhenTheFileIsGone() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Notes\n\nLychee orchard\n"])
        browser.share("Notes")
        XCTAssertTrue(browser.offersViewInMargin(), "the share sheet offers View in Margin")
        try FileManager.default.removeItem(at: browser.folder.appending(path: "Notes.md"))
        let sheet = browser.chooseViewInMargin(titled: "Notes")
        XCTAssertTrue(sheet.shows("Margin can’t find “Notes.md”."), "the sheet says the file is gone")
        sheet.done()
    }

    // MARK: Helpers

    private func tapLink(
        _ text: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let link = browser.app.webViews.links[text].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 30), "the page has the link \(text)", file: file, line: line)
        link.tap()
    }

    /// Checks, in the open `More` menu, that the sheet offers no Share, no `Go Back`, and no folder
    /// access.
    private func assertNothingLeavesTheSheet(
        in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertFalse(share.exists, "no Share", file: file, line: line)
        XCTAssertFalse(browser.app.buttons["Go Back"].exists, "no Go Back", file: file, line: line)
        XCTAssertFalse(browser.anyAccessOffer.exists, "no folder access", file: file, line: line)
    }

    private func assertBelowTheToolbar(
        _ heading: String, of sheet: MarginSheet, file: StaticString = #filePath, line: UInt = #line
    ) {
        let element = sheet.app.webViews.staticTexts[heading].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 30), "the page shows \(heading)", file: file, line: line)
        let toolbar = sheet.toolbar
        let placed = NSPredicate { _, _ in
            element.frame.minY >= toolbar.frame.maxY - 1 && element.frame.minY <= toolbar.frame.maxY + 100
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: placed, object: nil)], timeout: 10), .completed,
            "\(heading) is just below the sheet's toolbar: \(element.frame), toolbar \(toolbar.frame)", file: file,
            line: line)
    }
}
