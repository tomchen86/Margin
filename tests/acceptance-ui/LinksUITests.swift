import AVFoundation
import Vision
import XCTest

/// docs/specs/links/spec.md, through the app's interface.
@MainActor
final class LinksUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Leaving Margin

    func test_LINKS_1_1_handsWebLinksToTheBrowser() throws {
        quitAtTheEnd("com.apple.mobilesafari")
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [the web](https://margin.invalid/page)\n"])
        tapLink("the web", in: browser)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30), "the default browser opens")
        // Safari quits first, so Margin comes back without waiting on Safari's page. Activating Margin
        // straight from Safari once timed out on a CI runner (#128).
        safari.terminate()
        browser.app.comeBack()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader stays on the document")
    }

    func test_LINKS_1_1_handsOtherAppsAddressesToTheSystem() throws {
        quitAtTheEnd("com.apple.MobileSMS")
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [a message](sms:5551234)\n"])
        tapLink("a message", in: browser)
        let messages = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        XCTAssertTrue(messages.wait(for: .runningForeground, timeout: 30), "Messages opens")
    }

    func test_LINKS_1_1_handsAnHTMLDocumentsWebLinksToTheBrowser() throws {
        quitAtTheEnd("com.apple.mobilesafari")
        let browser = try openPage(
            #"<p>Kumquat orchard: <a href="https://margin.invalid/page">the web</a></p>"#)
        tapLink("the web", in: browser)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30), "the default browser opens")
        safari.terminate()
        browser.app.comeBack()
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader stays on the page")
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
        XCTAssertFalse(goBack(in: browser).appears(within: 1), "no Go Back on the first page")
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the reader shows Other.md")
        assertTitle("Other", in: browser)
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "Go Back appears")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "back on Notes.md")
        assertTitle("Notes", notNaming: "Other", in: browser)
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
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "Go Back appears")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "back on Notes.md")
        assertTitle("Notes", notNaming: "Page", in: browser)
        assertNoGoBack(in: browser)
    }

    func test_LINKS_3_1_opensADocumentLinkedFromAnHTMLPageAndGoesBack() throws {
        let browser = try openPage(
            #"<p>Kumquat orchard: <a href="Other.md">the other one</a></p>"#,
            with: ["Other.md": "# Other\n\nMango orchard\n"])
        XCTAssertFalse(goBack(in: browser).appears(within: 1), "no Go Back on the first page")
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the reader shows Other.md")
        assertTitle("Other", in: browser)
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "Go Back appears")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "back on Page.html")
        assertTitle("Page", notNaming: "Other", in: browser)
        assertNoGoBack(in: browser)
    }

    func test_LINKS_3_1_followsALinkAfterGoingBackWithinThePage() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the end](#end), [the other one](Other.md)\n\n## End\n",
            "Other.md": "# Other\n\nMango orchard\n",
        ])
        tapLink("the end", in: browser)
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "Go Back appears")
        goBack(in: browser).tap()
        assertNoGoBack(in: browser)
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "one tap on the link shows Other.md")
        assertTitle("Other", in: browser)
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

    func test_LINKS_4_1_scrollsToAHeadingOnAnHTMLPage() throws {
        let filler = (1...60).map { "<p>Paragraph \($0) of filler.</p>" }.joined(separator: "\n")
        let browser = try openPage(
            ##"<p>Kumquat orchard: <a href="#later">Jump to later</a></p>"## + "\n\(filler)\n"
                + #"<h2 id="later">Later</h2>"# + "\n\(filler)")
        tapLink("Jump to later", in: browser)
        try assertBelowTheToolbar("Later", in: browser)
    }

    // MARK: Other files

    func test_LINKS_5_2_showsTextImagesAndOtherFiles() throws {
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
        assertTitle("notes", in: browser)
        goBack(in: browser).tap()
        tapLink("the data", in: browser)
        XCTAssertTrue(browser.readerShows(#""fruit": "Guava grove""#), "a JSON file shows as its text")
        assertTitle("data", in: browser)
        goBack(in: browser).tap()
        tapLink("the photo", in: browser)
        let image = browser.app.webViews.images.firstMatch
        let shown = NSPredicate { _, _ in image.exists && image.frame.width >= 150 }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 30), .completed,
            "an image shows as WebKit shows it")
        assertTitle("photo", in: browser)
        goBack(in: browser).tap()
        tapLink("the archive", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t show “archive.zip”."), "any other file gets a message")
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "with Go Back")
    }

    func test_LINKS_5_2_showsALinkedSVGAsAnImage() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the drawing](diagram.svg)\n",
            "diagram.svg": #"<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100" role="img" "#
                + #"aria-label="diagram"><rect width="200" height="100" fill="orange"/></svg>"# + "\n",
        ])
        tapLink("the drawing", in: browser)
        // Without a viewport tag of its own, WebKit lays the drawing out at a desktop width and scales
        // it down to the page, so it is narrower than its 200 points.
        let image = browser.app.webViews.images["diagram"].firstMatch
        XCTAssertTrue(image.appears(within: 30), "the SVG file shows as an image")
        XCTAssertFalse(browser.readerShows("<svg", timeout: 1), "not as its XML")
    }

    func test_LINKS_6_1_saysWhenALinkedFileIsMissing() throws {
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [nothing](missing.md)\n"])
        tapLink("nothing", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t find “missing.md”."), "the reader says the file is missing")
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "with Go Back")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to the document")
    }

    // MARK: Out of reach

    func test_LINKS_7_3_asksForAccessThenOpensALinkOutOfReach() throws {
        let browser = try openTrip()
        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        XCTAssertFalse(browser.anyAccessOffer.appears(within: 1), "the alert asks, not a button")
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Days")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShows("Mango orchard"), "once granted, the reader shows Day 1.md")
        assertTitle("Day 1", in: browser)
        XCTAssertFalse(browser.anyAccessOffer.appears(within: 1), "with nothing more to ask for")
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "with Go Back")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to Trip.md")
        assertNoGoBack(in: browser)
    }

    func test_LINKS_7_3_asksForAccessToAFileItCantShowToo() throws {
        let browser = try openTrip(showing: "[the archive](../Days/archive.zip)")
        tapLink("the archive", in: browser)
        browser.assertAsksForAccess(to: "archive.zip", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Days")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShows("Margin can’t show “archive.zip”."), "once granted, the reader says so")
        XCTAssertFalse(browser.tryAgain.exists, "with nothing to try again")
    }

    func test_LINKS_16_1_staysOnThePageAndAsksAgainAfterCancel() throws {
        let browser = try openTrip()
        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        browser.tapInAlert("Cancel")
        XCTAssertFalse(browser.pickerOpens(timeout: 3), "Cancel opens no folder picker")
        assertStaysOnTrip(in: browser)

        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Days")
        browser.swipePickerAway()
        assertStaysOnTrip(in: browser)

        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
    }

    func test_LINKS_16_1_staysOnThePageAndAsksAgainAfterAFolderWithoutTheFile() throws {
        let browser = try openTrip(showing: "![photo](images/photo.png)")
        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Days")
        // Notes holds Trip.md and its photo, and not Day 1.md.
        browser.openInPicker("Notes", listing: "Trip")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShowsImage("photo"), "the photo in Notes shows: the grant is kept")
        XCTAssertFalse(browser.readerShows("Mango orchard", timeout: 5), "Notes gives no access to Day 1.md")
        assertStaysOnTrip(in: browser)
        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
    }

    func test_LINKS_17_1_keepsALinksAlertApartFromThePagesButton() throws {
        let browser = try openTrip(showing: "![photo](images/photo.png)")
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 30), "the page offers access for its photo")
        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        browser.tapInAlert("Cancel")
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 10), "the button is still there")
        browser.anyAccessOffer.tap()
        // Notes holds Trip.md and the photo. Trips, which the link needs, is not the page's to ask for.
        browser.assertAsksForAccess(to: "Notes", saying: DocumentBrowser.pageMessage(naming: "Notes"))
        browser.tapInAlert("Cancel")

        tapLink("day one", in: browser)
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Days")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShows("Mango orchard"), "once granted, the reader shows Day 1.md")
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "with Go Back")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to Trip.md")
        XCTAssertTrue(browser.readerShowsImage("photo"), "which shows its photo now, as Trips holds that too")
        XCTAssertTrue(browser.anyAccessOffer.staysAway(for: 5), "with nothing more to ask for")
    }

    func test_LINKS_17_1_aFolderFromTheButtonServesACancelledLinkAndOpensNothing() throws {
        let browser = try openTrip(showing: "![photo](images/photo.png)")
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 30), "the page offers access for its photo")
        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        browser.tapInAlert("Cancel")
        browser.anyAccessOffer.tap()
        browser.assertAsksForAccess(to: "Notes", saying: DocumentBrowser.pageMessage(naming: "Notes"))
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Notes", through: ["Trips"], listing: "images")
        // Trips holds the photo, and Day 1.md too.
        browser.goUpInPicker(from: "Notes", to: "Trips", listing: "Days")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShowsImage("photo"), "the page shows its photo now")
        XCTAssertFalse(browser.readerShows("Mango orchard", timeout: 5), "and doesn't open the cancelled link")
        assertStaysOnTrip(in: browser)
        tapLink("day one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the next tap opens Day 1.md, as Trips holds that too")
        XCTAssertFalse(browser.app.alerts.firstMatch.appears(within: 1), "with nothing more to ask for")
    }

    func test_LINKS_15_1_saysWhyALinkedFileCantBeReadAndTriesAgain() throws {
        let browser = try openTrip(showing: "[the list](../Days/Packing.txt)")
        try browser.lock("Trips/Days/Day 1.md")
        try browser.lock("Trips/Days/Packing.txt")
        tapLink("day one", in: browser)
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Days")
        browser.chooseFolderInPicker()
        // The folder is granted now, so there is none left to ask for.
        browser.assertCantOpen("Day 1.md", because: DocumentBrowser.noPermission)
        assertTitle("Day 1", in: browser)
        XCTAssertFalse(browser.anyAccessOffer.appears(within: 1), "no button offers access")
        XCTAssertFalse(browser.app.alerts.firstMatch.exists, "nor does an alert ask for it")
        try browser.unlock("Trips/Days/Day 1.md")
        browser.tryAgain.tap()
        XCTAssertTrue(browser.readerShows("Mango orchard"), "Try Again shows Day 1.md, which can be read now")
        XCTAssertFalse(browser.readerShows("can’t open", timeout: 1), "in place of the message")
        XCTAssertTrue(
            browser.app.buttons["Contents"].firstMatch.appears(within: 10), "with Contents for its heading")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "one Go Back returns to Trip.md")
        assertNoGoBack(in: browser)

        // The reader runs no page scripts for a text file, and Try Again works for it all the same.
        tapLink("the list", in: browser)
        browser.assertCantOpen("Packing.txt", because: DocumentBrowser.noPermission)
        assertTitle("Packing", in: browser)
        try browser.unlock("Trips/Days/Packing.txt")
        browser.tryAgain.tap()
        XCTAssertTrue(browser.readerShows("Papaya orchard"), "Try Again shows Packing.txt, which can be read now")
        XCTAssertFalse(browser.readerShows("can’t open", timeout: 1), "in place of the message")
    }

    /// Opens `Trips/Notes/Trip.md`, with files read as on a device: it holds `extra` and links to
    /// `../Days/Day 1.md`, out of reach like the photo `images/photo.png` beside it and the other
    /// files in `Days`.
    private func openTrip(showing extra: String = "", file: StaticString = #filePath, line: UInt = #line) throws
        -> DocumentBrowser
    {
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Trip.md": Data(
                    "# Trip\n\nLychee orchard: [day one](<../Days/Day 1.md>)\n\n\(extra)\n".utf8),
                "Trips/Notes/images/photo.png": DocumentBrowser.photo(),
                "Trips/Days/Day 1.md": Data("# Day 1\n\nMango orchard\n".utf8),
                "Trips/Days/Packing.txt": Data("Papaya orchard".utf8),
                "Trips/Days/archive.zip": Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Trip.md", file: file, line: line)
        return browser
    }

    /// Checks that the reader still shows Trip.md as it was: its text and title, no `Go Back`, and
    /// neither a button nor an alert that asks for access to the link's file.
    private func assertStaysOnTrip(
        in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader still shows Trip.md", file: file, line: line)
        assertTitle("Trip", in: browser, file: file, line: line)
        XCTAssertFalse(
            browser.anyAccessOffer.appears(within: 5), "no button offers access", file: file, line: line)
        XCTAssertFalse(
            browser.app.alerts.firstMatch.exists, "no alert asks before the next tap", file: file, line: line)
        XCTAssertFalse(goBack(in: browser).exists, "there is no Go Back", file: file, line: line)
    }

    // MARK: Commands

    func test_LINKS_8_2_sharesThePageShown() throws {
        let other = "# Other\n\nMango **orchard**\n"
        let browser = try followToOther(other)
        choose("Share", in: browser)
        // Share offers the page shown, Other, with Other.md's size.
        browser.assertSharing(named: "Other", size: Data(other.utf8).count)
    }

    func test_LINKS_8_2_showsTheSourceOfThePageShown() throws {
        let browser = try followToOther("# Other\n\nMango **orchard**\n")
        choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("Mango **orchard**"), "the source is Other.md's")
    }

    func test_LINKS_8_2_findsOnThePageShown() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the other one](Other.md)\n\nMango, Mango, Mango.\n",
            "Other.md": "# Other\n\nMango **orchard**\n",
        ])
        tapLink("the other one", in: browser)
        // The title can change first, and Find would then look through Notes.md.
        XCTAssertTrue(
            browser.app.webViews.links["the other one"].firstMatch.disappears(within: 30), "Notes.md gives way")
        assertTitle("Other", in: browser)
        XCTAssertTrue(browser.readerShows("Mango"), "the reader shows Other.md")
        browser.chooseFind()
        browser.assertFinds("Mango", count: "1 of 1")
    }

    func test_LINKS_8_2_findsInTheSourceOfThePageShown() throws {
        let browser = try followToOther("# Other\n\nMango **orchard**\n")
        choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("Mango **orchard**"), "the source is Other.md's")
        browser.chooseFind()
        browser.assertFinds("**orchard**", count: "1 of 1")
    }

    func test_LINKS_18_1_goesBackFromTheSourceToTheDocumentBefore() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the other one](Other.md), **ripe**\n",
            "Other.md": "# Other\n\nMango **orchard**\n",
        ])
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango"), "the reader shows Other.md")
        assertTitle("Other", in: browser)
        let contents = browser.app.buttons["Contents"].firstMatch
        XCTAssertTrue(contents.appears(within: 10), "Other.md has Contents for its heading")
        choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("Mango **orchard**"), "the source shows")
        XCTAssertTrue(contents.disappears(within: 10), "the source has none")
        choose("View Rendered", in: browser)
        let source = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS '**'")).firstMatch
        XCTAssertTrue(source.disappears(within: 30), "the source goes")
        XCTAssertTrue(contents.appears(within: 30), "the rendered page is back")
        choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("Mango **orchard**"), "the source shows again")
        goBack(in: browser).tap()
        // The link, not only its words, which the source of Notes.md would show too.
        XCTAssertTrue(
            browser.app.webViews.links["the other one"].firstMatch.appears(within: 30),
            "one Go Back returns to Notes.md, rendered")
        XCTAssertFalse(source.exists, "no source shows")
        assertTitle("Notes", notNaming: "Other", in: browser)
        assertNoGoBack(in: browser)
    }

    func test_LINKS_10_2_growsTheMessagesAtTheLargestTextSize() throws {
        // Sideways, the short message fits on one line at either size, so its height is one line's,
        // which grows with the font: about 3.1 times, from 17 to 53 points. A font that stops growing
        // early, at 28 points say, would wrap a phone's narrow column and look tall there.
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        let regular = try messageHeight()
        let largest = try messageHeight(arguments: Self.largestText)
        XCTAssertGreaterThan(
            largest, 2.5 * regular, "the message's line grows from \(regular) to over 2.5 times that: \(largest)")

        // The page for a file that can't be read, its reason included, grows as far. The owner gets to it with the phone
        // upright: sideways, the More menu is taller than the screen at this size, which cuts View Source in half.
        XCUIDevice.shared.orientation = .portrait
        let browser = try DocumentBrowser.files(
            ["x.md": Data("# Notes\n\nLychee orchard\n".utf8)], arguments: Self.largestText)
        browser.launchOpening("x.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows x.md")
        try browser.lock("x.md")
        choose("View Source", in: browser)
        browser.assertCantOpen("x.md", because: DocumentBrowser.noPermission)
        XCUIDevice.shared.orientation = .landscapeLeft
        let page = browser.app.webViews.firstMatch
        assertSideways(page)
        // Its lines break anew once it has turned.
        Thread.sleep(forTimeInterval: 1)
        let title = browser.app.webViews.staticTexts["Margin can’t open “x.md”."].firstMatch.frame.height
        XCTAssertGreaterThan(title, 2.5 * regular, "the first line is over 2.5 times \(regular) tall too: \(title)")
        // At the largest size the reason takes three lines, each as tall as the first line is.
        let reason = browser.app.webViews.staticTexts[DocumentBrowser.noPermission].firstMatch.frame.height
        XCTAssertGreaterThan(reason, 2.5 * title, "the reason is over 2.5 times \(title) tall: \(reason)")
        // The button may start below the screen, where its frame could be cut off.
        page.swipeUp()
        // A button keeps a small font of its own unless it is given the page's.
        let button = browser.tryAgain.frame.height
        XCTAssertGreaterThan(button, 2.5 * regular, "Try Again is over 2.5 times \(regular) tall too: \(button)")
    }

    /// Launch arguments for the largest text size the owner can choose.
    private static let largestText = [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]

    func test_LINKS_11_2_offersNoShareOrSourceOnACantShowPage() throws {
        let browser = try DocumentBrowser.files([
            "Notes.md": Data("# Notes\n\nLychee orchard: [the archive](archive.zip)\n".utf8),
            "archive.zip": Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)),
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md")
        tapLink("the archive", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t show “archive.zip”."), "the reader can't show the archive")
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "with Go Back")
        assertMoreOffersOnlyFind(in: browser)
    }

    func test_LINKS_11_2_offersNoShareOrSourceOnAMessage() throws {
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard: [nothing](missing.md)\n"])
        tapLink("nothing", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t find “missing.md”."), "the reader says the file is missing")
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "with Go Back")
        assertMoreOffersOnlyFind(in: browser)
    }

    func test_LINKS_11_2_offersNoShareOrSourceOnACantOpenPage() throws {
        let browser = try openNotes(["Notes.md": "# Notes\n\nLychee orchard\n"])
        let contents = browser.app.buttons["Contents"].firstMatch
        XCTAssertTrue(contents.appears(within: 10), "Notes.md has Contents for its heading")
        try browser.lock("Notes.md")
        choose("View Source", in: browser)
        browser.assertCantOpen("Notes.md", because: DocumentBrowser.noPermission)
        XCTAssertTrue(contents.disappears(within: 10), "the message has none")
        assertMoreOffersOnlyFind(in: browser)
    }

    /// The same file is two pages here: the document, and the message a link back to it shows later. The first keeps
    /// what it had, as WebKit brings it back as it was.
    func test_LINKS_11_2_offersThemAgainOnTheDocumentBehindAMessage() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the other one](Other.md)\n",
            "Other.md": "# Other\n\nMango orchard: [back to the notes](Notes.md)\n",
        ])
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the reader shows Other.md")
        try browser.lock("Notes.md")
        tapLink("back to the notes", in: browser)
        browser.assertCantOpen("Notes.md", because: DocumentBrowser.noPermission)
        assertTitle("Notes", notNaming: "Other", in: browser)
        assertMoreOffersOnlyFind(in: browser)
        // A tap below the menu closes it.
        browser.app.webViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(browser.app.buttons["Find"].disappears(within: 5), "the menu closes")

        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Mango orchard"), "Go Back returns to Other.md")
        assertTitle("Other", in: browser)
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "and then to Notes.md, as it was read before")
        assertNoGoBack(in: browser)
        XCTAssertTrue(
            browser.app.buttons["Contents"].firstMatch.appears(within: 10), "with Contents for its heading")
        browser.app.buttons["More"].firstMatch.tap()
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertTrue(share.appears(within: 5), "with Share")
        XCTAssertTrue(browser.app.buttons["View Source"].exists, "and View Source")
    }

    /// Opens the `More` menu and checks that it offers Find, and no Share, View Source, or View Rendered.
    private func assertMoreOffersOnlyFind(
        in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.appears(within: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        XCTAssertTrue(
            browser.app.buttons["Find"].appears(within: 5), "the More menu offers Find", file: file,
            line: line)
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertFalse(share.exists, "no Share, since the page shows no file", file: file, line: line)
        XCTAssertFalse(browser.app.buttons["View Source"].exists, "no View Source", file: file, line: line)
        XCTAssertFalse(browser.app.buttons["View Rendered"].exists, "no View Rendered", file: file, line: line)
    }

    /// Follows a link to `x.md`, which does not exist, in a new launch with `arguments`, and measures
    /// how tall the page that says so is.
    private func messageHeight(arguments: [String] = []) throws -> CGFloat {
        let browser = try DocumentBrowser.files(
            ["Notes.md": Data("# Notes\n\nLychee orchard: [nothing](x.md)\n".utf8)], arguments: arguments)
        defer { browser.app.terminate() }
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md")
        tapLink("nothing", in: browser)
        let message = browser.app.webViews.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "can’t find")
        ).firstMatch
        XCTAssertTrue(message.appears(within: 30), "the reader says the file is missing")
        assertSideways(browser.app.webViews.firstMatch)
        return message.frame.height
    }

    /// Checks that `page` lies on its side within 10 s, once the phone has turned.
    private func assertSideways(_ page: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let sideways = NSPredicate { _, _ in page.frame.width > page.frame.height }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: sideways, object: nil)], timeout: 10), .completed,
            "the page turns with the phone", file: file, line: line)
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
        assertTitle("Other", in: browser, file: file, line: line)
        return browser
    }

    // MARK: Links that ask for a new window

    func test_LINKS_21_1_opensAFileInThePageAndGoesBack() throws {
        let browser = try openPage(
            #"<p>Kumquat orchard: <a href="Other.md" target="_blank">the other one</a></p>"#,
            with: ["Other.md": "# Other\n\nMango orchard\n"])
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the reader shows Other.md")
        assertTitle("Other", in: browser)
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "Go Back appears")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "back on Page.html")
        assertTitle("Page", notNaming: "Other", in: browser)
        assertNoGoBack(in: browser)
    }

    func test_LINKS_21_1_scrollsToAHeadingOnThePage() throws {
        let filler = (1...60).map { "<p>Paragraph \($0) of filler.</p>" }.joined(separator: "\n")
        let browser = try openPage(
            ##"<p>Kumquat orchard: <a href="#later" target="_blank">Jump to later</a></p>"## + "\n\(filler)\n"
                + #"<h2 id="later">Later</h2>"# + "\n\(filler)")
        tapLink("Jump to later", in: browser)
        try assertBelowTheToolbar("Later", in: browser)
    }

    func test_LINKS_21_1_handsWebLinksToTheBrowserAtOnce() throws {
        quitAtTheEnd("com.apple.mobilesafari")
        let browser = try openPage(
            #"<p>Kumquat orchard: <a href="https://margin.invalid/page" target="_blank">the web</a></p>"#)
        tapLink("the web", in: browser)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30), "the default browser opens")
        safari.terminate()
        browser.app.comeBack()
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader stays on the page")
    }

    func test_LINKS_21_1_asksForAccessToAFileAndShowsAFolderOutOfReach() throws {
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Page.html": "<!doctype html><title>Kumquats</title><p>Kumquat orchard</p>\n"
                    + #"<p><a href="../Days/Day 1.md" target="_blank">day one</a></p>"# + "\n"
                    + #"<p><a href="../Days/" target="_blank">all days</a></p>"# + "\n",
                "Trips/Days/Day 1.md": "# Day 1\n\nMango orchard\n",
            ], arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Page.html")
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        tapLink("day one", in: browser)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        XCTAssertFalse(browser.anyAccessOffer.appears(within: 1), "the alert asks, not a button")
        browser.tapInAlert("Cancel")
        tapLink("all days", in: browser)
        assertBrowserShows("Days", beside: "Notes", in: browser)
    }

    // MARK: Folders

    func test_LINKS_23_1_showsTheFolderInTheDocumentBrowser() throws {
        let links = ["across": "../Days", "beside": "Photos", "its own": "./"]
        let browser = try openDocument(linkingTo: links)
        // The folder, and what else the folder that holds it does, a different one each time, as the
        // browser may open where it was before.
        for (link, folder, other) in [
            ("across", "Days", "Notes"), ("beside", "Photos", "Trip"), ("its own", "Notes", "Days"),
        ] {
            tapLink(link, in: browser)
            assertBrowserShows(folder, beside: other, in: browser)
            browser.launchOpening("Trips/Notes/Trip.md")
            XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Trip.md again")
        }
        tapLink("across", in: browser)
        assertBrowserShows("Days", beside: "Notes", in: browser)
        openFolder("Days", listing: "Day 1", in: browser)
        browser.open("Day 1")
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the folder opens, and a document in it")
    }

    func test_LINKS_23_1_showsAFolderOutOfReach() throws {
        let browser = try openDocument(linkingTo: ["across": "../Days/"], arguments: DocumentBrowser.deviceSandbox)
        tapLink("across", in: browser)
        assertBrowserShows("Days", beside: "Notes", in: browser)
        assertAsksForNoAccess(in: browser)
    }

    /// Without the final `/`, the address looks like a file's wherever iOS keeps the app from looking.
    /// `-SimulateSandbox` has to keep it from looking here, as iOS does on a device: the simulator
    /// would let it see that `Days` is a folder.
    func test_LINKS_23_1_asksForAccessToAFolderThatLooksLikeAFileThenShowsIt() throws {
        let browser = try openDocument(linkingTo: ["across": "../Days"], arguments: DocumentBrowser.deviceSandbox)
        tapLink("across", in: browser)
        browser.assertAsksForAccess(to: "Days", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Days")
        browser.chooseFolderInPicker()
        assertBrowserShows("Days", beside: "Notes", in: browser)
    }

    /// A folder on the document's own path can't be a file, though its address looks like one's.
    func test_LINKS_23_1_asksForNoAccessToAFolderTheDocumentIsIn() throws {
        // The folder behind On My iPhone is the location's top one. No folder the owner can choose holds it.
        let links = [
            "the trip": "../../Trips", "the top": "../../../",
            "the top by name": "../../../../File%20Provider%20Storage",
        ]
        let browser = try openDocument(linkingTo: links, arguments: DocumentBrowser.deviceSandbox)
        tapLink("the trip", in: browser)
        assertBrowserShows("Trips", beside: "Harvest", in: browser)
        for link in ["the top", "the top by name"] {
            browser.launchOpening("Trips/Notes/Trip.md")
            XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Trip.md again")
            tapLink(link, in: browser)
            // What the document browser shows for it is up to iOS. The web view goes when the document closes.
            let page = browser.app.webViews.firstMatch
            let message = page.staticTexts["Margin can’t show “File Provider Storage”."].firstMatch
            let answered = NSPredicate { _, _ in message.exists || !page.exists }
            XCTAssertEqual(
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: answered, object: nil)], timeout: 30),
                .completed, "the document closes, or the reader says it can't show the folder")
            assertAsksForNoAccess(in: browser)
        }
    }

    func test_LINKS_23_1_treatsAPackageAsAFile() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the report](Report.pages)\n",
            "Report.pages/Index.txt": "Papaya orchard",
        ])
        tapLink("the report", in: browser)
        assertCannotShow("Report.pages", in: browser)
    }

    func test_LINKS_24_1_saysWhenTheBrowserCantShowAFolder() throws {
        let browser = try openDocument(linkingTo: ["the system's": "/System/Library/CoreServices"])
        tapLink("the system's", in: browser)
        assertCannotShow("CoreServices", in: browser)
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to the document")
    }

    func test_LINKS_24_1_keepsTheDocumentOpenForAScript() throws {
        // With the folder in the app's reach, then out of it, as on a device.
        for arguments in [[], DocumentBrowser.deviceSandbox] {
            let browser = try DocumentBrowser.files(
                [
                    "Page.html": "<!doctype html><title>Kumquats</title><p>Kumquat orchard</p>\n"
                        + #"<p><button onclick="location = 'Photos/'">Album</button></p>"# + "\n"
                        + #"<p><button onclick="document.getElementById('album').click()">Slides</button></p>"# + "\n"
                        + #"<p><a id="album" href="Photos/">a link</a></p>"# + "\n",
                    "Photos/List.md": "# List\n",
                ], arguments: arguments)
            browser.launchOpening("Page.html")
            for name in ["Album", "Slides"] {
                XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
                browser.app.webViews.buttons[name].firstMatch.tap()
                assertCannotShow("Photos", in: browser)
                goBack(in: browser).tap()
            }
            XCTAssertTrue(browser.readerShows("Kumquat orchard"), "Go Back returns to the document")
        }
    }

    /// Checks that the document is closed and the document browser shows `folder` and, in the same
    /// folder, `other`.
    private func assertBrowserShows(
        _ folder: String, beside other: String, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // The browser slides up over the document as it closes, so its cells exist before they can be tapped.
        // The web view goes when the document closes. Whether it is hittable is no question for a wait: asked
        // as the web view goes, it fails the test.
        let cell = browser.cell(folder)
        let page = browser.app.webViews.firstMatch
        let shown = NSPredicate { _, _ in !page.exists && cell.exists && cell.isHittable }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 30), .completed,
            "the document browser shows \(folder), in front of the document", file: file, line: line)
        XCTAssertTrue(browser.cell(other).exists, "in the folder that holds it", file: file, line: line)
    }

    /// Taps the folder `name` in the document browser until the browser lists `entry`, which is in it.
    /// On a slow runner the browser can drop a tap that arrives before it handles taps, as
    /// ``DocumentBrowser/open(_:file:line:)`` says.
    private func openFolder(
        _ name: String, listing entry: String, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let folder = browser.cell(name)
        for _ in 1...3 where folder.exists && folder.isHittable {
            folder.tap()
            if browser.cell(entry).appears(within: 10) { return }
        }
        XCTAssertTrue(
            browser.cell(entry).appears(within: 30), "\(name) opens and lists \(entry)", file: file,
            line: line)
    }

    /// Checks that the reader says it can't show `folder`, with `Go Back`.
    private func assertCannotShow(
        _ folder: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            browser.readerShows("Margin can’t show “\(folder)”."), "the reader says so", file: file, line: line)
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "with Go Back", file: file, line: line)
        assertAsksForNoAccess(in: browser, file: file, line: line)
    }

    /// Opens `Trips/Notes/Trip.md`, which holds `links`, each a link's text and address, with the
    /// folder `Photos` beside it, the folder `Trips/Days` beside its own, and `Harvest.md` beside `Trips`.
    private func openDocument(linkingTo links: [String: String], arguments: [String] = []) throws -> DocumentBrowser {
        let list = links.map { "- [\($0.key)](\($0.value))\n" }.sorted().joined()
        let browser = try DocumentBrowser.files(
            [
                "Harvest.md": "# Harvest\n",
                "Trips/Notes/Trip.md": "# Trip\n\nLychee orchard\n\n\(list)",
                "Trips/Notes/Photos/List.md": "# List\n",
                "Trips/Days/Day 1.md": "# Day 1\n\nMango orchard\n",
            ], arguments: arguments)
        browser.launchOpening("Trips/Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Trip.md")
        return browser
    }

    /// Checks that the app asks for no folder, neither in an alert nor with a button on the page.
    private func assertAsksForNoAccess(
        in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertFalse(
            browser.anyAccessOffer.appears(within: 1), "no button offers access", file: file, line: line)
        XCTAssertFalse(browser.app.alerts.firstMatch.exists, "no alert asks for access", file: file, line: line)
    }

    // MARK: The navigation bar

    func test_LINKS_12_1_namesOnlyThePageShownInTheNavigationBar() throws {
        let browser = try openNotes([
            "Notes.md": "# Notes\n\nLychee orchard: [the other one](Other.md)\n",
            "Other.md": "# Other\n\nMango orchard\n",
        ])
        tapLink("the other one", in: browser)
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the reader shows Other.md")
        assertTitle("Other", in: browser)
        assertNavigationBar(names: "Other", notNaming: "Notes", in: browser)
        try assertNavigationBarDraws("Other", notDrawing: "Notes", in: browser)
        XCTAssertTrue(goBack(in: browser).appears(within: 10), "Go Back appears")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "back on Notes.md")
        assertTitle("Notes", in: browser)
        assertNavigationBar(names: "Notes", notNaming: "Other", in: browser)
        try assertNavigationBarDraws("Notes", notDrawing: "Other", in: browser)
    }

    // MARK: Audio and video

    func test_LINKS_14_1_playsAudioAndVideoInThePageOnlyWhenTheOwnerStartsThem() throws {
        // WebKit's player names its parts in the device's language, so the test reads what doesn't
        // depend on it: the times the player shows, such as `00:01`, and the picture. The clip is a
        // second of black, then a second of white: the picture stays black until the clip plays,
        // and turns light once it has played to its end. A QuickTime film as well as an MP4, so a
        // reader that knows only some kinds of video doesn't pass.
        let browser = try DocumentBrowser.files([
            "Notes.md": Data(
                "# Notes\n\nLychee orchard: [the birdsong](Birdsong.wav), [the clip](Clip.mp4), [the film](Film.mov)\n"
                    .utf8),
            "Birdsong.wav": DocumentBrowser.audio(seconds: 3),
            "Clip.mp4": try DocumentBrowser.video(shades: [0, 255]),
            "Film.mov": try DocumentBrowser.video(shades: [0, 255], fileType: .mov),
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md")
        tapLink("the birdsong", in: browser)
        assertTitle("Birdsong", in: browser)
        // Longer than the audio, so audio that starts by itself has played to its end.
        Thread.sleep(forTimeInterval: 3)
        let elapsed = playerTimes(in: browser).filter { !$0.hasPrefix("-") }
        XCTAssertTrue(
            elapsed.allSatisfy { $0 == "00:00" }, "the audio didn't play by itself: the player shows \(elapsed)")
        XCTAssertTrue(goBack(in: browser).isHittable, "Go Back can be tapped on the audio page")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to Notes.md")
        tapLink("the clip", in: browser)
        let video = try assertVideoWaits("Clip.mp4", in: browser)
        // The owner starts it, and it plays in the page to its end, with Go Back still in reach.
        tap(CGPoint(x: video.midX, y: video.midY), in: browser)
        let played = NSPredicate { _, _ in (self.shade(of: video, in: browser) ?? 0) > 0.3 }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: played, object: nil)], timeout: 10), .completed,
            "a tap on the video plays it to its last frame, light")
        XCTAssertTrue(
            goBack(in: browser).isHittable,
            "Go Back can still be tapped: the video played in the page, not in full screen")
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to Notes.md")
        tapLink("the film", in: browser)
        try assertVideoWaits("Film.mov", in: browser)
        goBack(in: browser).tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to Notes.md")
    }

    func test_LINKS_14_1_letsTheOwnerChooseFullScreen() throws {
        // About as wide as a phone: WebKit's player leaves out the buttons it has no room for.
        let side = 320
        let browser = try DocumentBrowser.files([
            "Notes.md": Data("# Notes\n\nLychee orchard: [the clip](Clip.mp4)\n".utf8),
            "Clip.mp4": try DocumentBrowser.video(shades: [0, 255, 0, 255, 0, 255], side: side),
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md")
        tapLink("the clip", in: browser)
        let video = try assertVideoWaits("Clip.mp4", atLeast: CGFloat(side), in: browser)
        // The player's own buttons are nothing XCUITest can find. Once a tap has started the clip they show, the one
        // for full screen at the top left.
        tap(CGPoint(x: video.midX, y: video.midY), in: browser)
        Thread.sleep(forTimeInterval: 1)
        tap(CGPoint(x: video.minX + 24, y: video.minY + 24), in: browser)
        let more = browser.app.buttons["More"].firstMatch
        let covered = NSPredicate { _, _ in !more.isHittable }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: covered, object: nil)], timeout: 10), .completed,
            "the clip fills the screen, over the navigation bar")
        // The full-screen player is iOS's, and a tap brings up its buttons, or takes them away.
        for _ in 1...3 where !browser.app.system(.fullScreenClose).exists {
            browser.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
            _ = browser.app.system(.fullScreenClose).appears(within: 2)
        }
        browser.app.assertSystem(.fullScreenClose, "the clip in full screen can be closed", timeout: 5).tap()
        let back = NSPredicate { _, _ in more.isHittable }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: back, object: nil)], timeout: 10), .completed,
            "and closed, leaves the navigation bar in reach again")
    }

    // MARK: Helpers

    private func tap(_ point: CGPoint, in browser: DocumentBrowser) {
        browser.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
    }

    /// Quits the app `bundleIdentifier` when the test ends, pass or fail, so that neither the next
    /// test nor a retry of this one starts with it in front (#128).
    private func quitAtTheEnd(_ bundleIdentifier: String) {
        addTeardownBlock {
            let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
            if app.state != .notRunning { app.terminate() }
        }
    }

    /// Checks, for up to 10 s, that one snapshot of the navigation bar holds an element labelled
    /// `shown`, so it is the reader's bar, and none labelled `left`, or `left` and more after a
    /// comma, as VoiceOver would read it.
    private func assertNavigationBar(
        names shown: String, notNaming left: String, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // Polled by hand, not by an XCTWaiter, as readerShowsImage is (#128).
        let right = { (labels: [String]) in
            labels.contains(shown) && !labels.contains { $0 == left || $0.hasPrefix(left + ",") }
        }
        let deadline = Date.now.addingTimeInterval(10)
        var labels = navigationBarLabels(in: browser)
        while !right(labels), Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.5)
            labels = navigationBarLabels(in: browser)
        }
        XCTAssertTrue(
            right(labels), "the navigation bar names \(shown), and nothing in it names \(left): \(labels)",
            file: file, line: line)
    }

    /// Checks, for up to 10 s, that the navigation bar's picture shows the word `shown` and nowhere
    /// the word `left`, as the owner sees it, by reading the text in a screenshot of the bar (#143).
    /// What VoiceOver reads (``assertNavigationBar(names:notNaming:in:file:line:)``) can differ from
    /// what is drawn, as for a title hidden from VoiceOver but still on screen.
    private func assertNavigationBarDraws(
        _ shown: String, notDrawing left: String, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let words = { (lines: [String]) in
            lines.flatMap { $0.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) }
        }
        let right = { (lines: [String]) in words(lines).contains(shown) && !words(lines).contains(left) }
        let deadline = Date.now.addingTimeInterval(10)
        var lines = try drawnText(of: browser.app.navigationBars.firstMatch)
        while !right(lines), Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.5)
            lines = try drawnText(of: browser.app.navigationBars.firstMatch)
        }
        XCTAssertTrue(
            right(lines), "the navigation bar shows \(shown), and nowhere \(left), on screen: \(lines)", file: file,
            line: line)
    }

    /// The lines of text the system's text recognition reads in a screenshot of `element`.
    private func drawnText(of element: XCUIElement) throws -> [String] {
        guard let image = element.screenshot().image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    /// Opens `Page.html`, an HTML page whose body is `body`, with `files` beside it.
    private func openPage(
        _ body: String, with files: [String: String] = [:], file: StaticString = #filePath, line: UInt = #line
    ) throws -> DocumentBrowser {
        let browser = try DocumentBrowser.files(
            files.merging(["Page.html": "<!doctype html><title>Kumquats</title>\n\(body)\n"]) { $1 })
        browser.launchOpening("Page.html")
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html", file: file, line: line)
        return browser
    }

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
        XCTAssertTrue(link.appears(within: 30), "the page has the link \(text)", file: file, line: line)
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

    private func goBack(in browser: DocumentBrowser) -> XCUIElement {
        browser.app.buttons["Go Back"].firstMatch
    }

    /// Waits for the page's `<video>` after a link to `name`, a clip ``DocumentBrowser/video(shades:side:fileType:)``
    /// made black, then white, at least `side` points across; then checks, 3 s later, that the video isn't in
    /// full screen and hasn't played: Go Back can be tapped, the video is below the navigation bar, and its picture
    /// is still the clip's black first frame. Returns where the video is.
    @discardableResult
    private func assertVideoWaits(
        _ name: String, atLeast side: CGFloat = 64, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> CGRect {
        var found: CGRect?
        let shown = NSPredicate { _, _ in
            found = browser.pageSquare(atLeast: side)
            return found != nil
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 30), .completed,
            "the reader shows \(name)'s page, with its `<video>`", file: file, line: line)
        let video = try XCTUnwrap(found, file: file, line: line)
        // Longer than the clip, so one that starts by itself has played to its end, and one that
        // goes to full screen has done so.
        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(
            goBack(in: browser).isHittable, "Go Back can be tapped: \(name) isn't in full screen over the reader",
            file: file, line: line)
        let bar = browser.app.navigationBars.firstMatch
        XCTAssertLessThanOrEqual(
            bar.frame.maxY, video.minY + 0.5, "\(name) is in the page, below the navigation bar: \(video)",
            file: file, line: line)
        // The first frame reads 0 and the last about 0.45 on margin-spec, through the player's own
        // shading.
        let still = try XCTUnwrap(
            shade(of: video, in: browser), "the screen's picture of \(video)", file: file, line: line)
        XCTAssertLessThan(
            still, 0.15, "the picture is \(name)'s first frame, black: it didn't play by itself (\(still))",
            file: file, line: line)
        return video
    }

    /// The times WebKit's player shows in the page, such as `00:01` or `-00:02`, read from the
    /// values of one snapshot of it. A player that hasn't played may show none.
    private func playerTimes(in browser: DocumentBrowser) -> [String] {
        guard let page = try? browser.app.webViews.firstMatch.snapshot() else { return [] }
        var times: [String] = []
        var pending = [page]
        while let element = pending.popLast() {
            if let value = element.value as? String, value.wholeMatch(of: /-?\d+:\d\d/) != nil { times.append(value) }
            pending += element.children
        }
        return times
    }

    /// The median luminance, 0 black to 1 white, of what the screen shows in `frame`, 4 points in
    /// from its edges. Nil if the screen's picture can't be read there.
    private func shade(of frame: CGRect, in browser: DocumentBrowser) -> Double? {
        let screenshot = browser.app.screenshot().image
        guard let image = screenshot.cgImage else { return nil }
        let scale = CGFloat(image.width) / screenshot.size.width
        let area = frame.insetBy(dx: 4, dy: 4)
        let crop = CGRect(
            x: area.minX * scale, y: area.minY * scale, width: area.width * scale, height: area.height * scale)
        guard let part = image.cropping(to: crop.integral) else { return nil }
        let width = part.width
        let height = part.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var luminances: [Double] = []
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[index])
            let green = Double(pixels[index + 1])
            let blue = Double(pixels[index + 2])
            luminances.append((0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255)
        }
        luminances.sort()
        return luminances.isEmpty ? nil : luminances[luminances.count / 2]
    }

    /// Checks that `Go Back` is gone within 10 s, as on the first page.
    private func assertNoGoBack(in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line) {
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: goBack(in: browser))], timeout: 10),
            .completed, "no Go Back on the first page", file: file, line: line)
    }

    /// Checks that the navigation bar names `name`: an element in it is labelled exactly `name`.
    /// `Other.md` and a page's own `<title>` do not count. DocumentGroup's own title element can be
    /// labelled with the first document's name whatever page shows (LINKS-12.1), so back on that
    /// document the check also needs `notNaming`, the page left, to be named nowhere in the bar.
    private func assertTitle(
        _ name: String, notNaming left: String? = nil, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let title = browser.app.navigationBars.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", name)).firstMatch
        XCTAssertTrue(title.appears(within: 10), "the title names \(name)", file: file, line: line)
        if let left { assertNavigationBar(names: name, notNaming: left, in: browser, file: file, line: line) }
    }

    /// Every label in the navigation bar, read from one snapshot of it, so the bar can't change
    /// half-way through.
    private func navigationBarLabels(in browser: DocumentBrowser) -> [String] {
        guard let bar = try? browser.app.navigationBars.firstMatch.snapshot() else { return [] }
        var labels: [String] = []
        var pending = [bar]
        while let element = pending.popLast() {
            if !element.label.isEmpty { labels.append(element.label) }
            pending += element.children
        }
        return labels
    }

    private func assertBelowTheToolbar(
        _ heading: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let element = browser.app.webViews.staticTexts[heading].firstMatch
        XCTAssertTrue(element.appears(within: 30), "the page shows \(heading)", file: file, line: line)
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
        XCTAssertTrue(more.appears(within: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let button = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", item)).firstMatch
        XCTAssertTrue(button.appears(within: 5), "the More menu offers \(item)", file: file, line: line)
        button.tap()
    }
}
