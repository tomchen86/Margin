import XCTest

/// docs/specs/local-files/spec.md, through the app's interface, with files read as on a device.
@MainActor
final class LocalFilesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func test_LOCALFILES_2_3_LOCALFILES_10_1_asksForTheDocumentsFolderThenOpensThePickerThere() throws {
        let browser = try DocumentBrowser.files(
            [
                "Notes/Trip.md": Data("# Trip\n\nLychee orchard\n\n![photo](images/photo.png)\n".utf8),
                "Notes/images/photo.png": DocumentBrowser.photo(),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"))
        XCTAssertFalse(browser.readerShowsImage("photo", timeout: 1), "the image is out of reach")
        assertOffersAccessAtTheBottom(in: browser)
        browser.accessOffer.tap()
        browser.assertAsksForAccess(to: "Notes", saying: DocumentBrowser.pageMessage(naming: "Notes"))
        browser.tapInAlert("Choose Folder")
        browser.assertPickerShows("Notes", listing: "images")
    }

    func test_LOCALFILES_2_3_LOCALFILES_10_1_asksForTheFolderHoldingTheDocumentAndTheBlockedFile() throws {
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Trip.md": Data("# Trip\n\nMango orchard\n\n![photo](../Shared/photo.png)\n".utf8),
                "Trips/Shared/photo.png": DocumentBrowser.photo(),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Mango orchard"))
        assertOffersAccessAtTheBottom(in: browser)
        browser.accessOffer.tap()
        browser.assertAsksForAccess(to: "Trips", saying: DocumentBrowser.pageMessage(naming: "Trips"))
        browser.tapInAlert("Cancel")
        XCTAssertFalse(browser.pickerOpens(timeout: 3), "Cancel opens no folder picker")
        XCTAssertTrue(browser.readerShows("Mango orchard"), "and leaves the page")
        assertOffersAccessAtTheBottom(in: browser)
        browser.accessOffer.tap()
        browser.assertAsksForAccess(to: "Trips", saying: DocumentBrowser.pageMessage(naming: "Trips"))
        browser.tapInAlert("Choose Folder")
        browser.assertPickerShows("Trips", listing: "Shared")
    }

    func test_LOCALFILES_2_3_offersTheButtonWhenAScriptClicksALink() throws {
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Page.html": Data(
                    """
                    <!doctype html><title>Page</title>
                    <p>Kumquat orchard: <a href="../Days/Day 1.md">day one</a></p>
                    <script>setTimeout(() => document.querySelector("a").click(), 1000)</script>

                    """.utf8),
                "Trips/Days/Day 1.md": Data("# Day 1\n\nMango orchard\n".utf8),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Page.html")
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        assertOffersAccessAtTheBottom(in: browser)
        XCTAssertFalse(
            browser.app.alerts.firstMatch.appears(within: 3), "no alert asks, as the owner tapped no link")
        XCTAssertTrue(browser.readerShows("Kumquat orchard", timeout: 1), "the reader still shows Page.html")
        browser.accessOffer.tap()
        browser.assertAsksForAccess(to: "Trips", saying: DocumentBrowser.pageMessage(naming: "Trips"))
    }

    func test_LOCALFILES_2_3_offersTheButtonWhenTheOwnerSubmitsAForm() throws {
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Page.html": Data(
                    """
                    <!doctype html><title>Page</title>
                    <p>Papaya orchard</p>
                    <form action="../Days/Day 1.md"><button>Open day one</button></form>

                    """.utf8),
                "Trips/Days/Day 1.md": Data("# Day 1\n\nMango orchard\n".utf8),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Page.html")
        XCTAssertTrue(browser.readerShows("Papaya orchard"), "the reader shows Page.html")
        XCTAssertFalse(browser.anyAccessOffer.appears(within: 1), "nothing is out of reach before the tap")
        let submit = browser.app.webViews.buttons["Open day one"].firstMatch
        XCTAssertTrue(submit.appears(within: 10), "the page shows the form's button")
        submit.tap()
        XCTAssertFalse(
            browser.app.alerts.firstMatch.appears(within: 3), "no alert asks, as the owner tapped no link")
        assertOffersAccessAtTheBottom(in: browser)
        XCTAssertTrue(browser.readerShows("Papaya orchard", timeout: 1), "the reader still shows Page.html")
        browser.accessOffer.tap()
        browser.assertAsksForAccess(to: "Trips", saying: DocumentBrowser.pageMessage(naming: "Trips"))
    }

    func test_LOCALFILES_3_1_aGrantReloadsThePageAndLastsAcrossLaunches() throws {
        let browser = try DocumentBrowser.files(
            [
                "Notes/Trip.md": Data(
                    "# Trip\n\nNectarine orchard\n\n![photo](images/photo.png)\n\n![missing](images/missing.png)\n".utf8
                ),
                "Notes/images/photo.png": DocumentBrowser.photo(),
                "Notes/Days/Day 1.md": Data("# Day 1\n\nOlive orchard\n\n![day](../images/photo.png)\n".utf8),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Notes/Trip.md")
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 30), "the page offers access")
        browser.anyAccessOffer.tap()
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Notes", listing: "images")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShowsImage("photo"), "the page reloads and shows the image")
        XCTAssertTrue(
            browser.anyAccessOffer.staysAway(for: 10), "the offer is gone, though images/missing.png does not exist")

        browser.launchOpening("Notes/Trip.md", "Notes/Days/Day 1.md")
        XCTAssertTrue(browser.readerShowsImage("photo"), "the grant lasts across launches")
        XCTAssertFalse(browser.anyAccessOffer.appears(within: 10), "no offer after relaunching")
        browser.close()

        XCTAssertTrue(browser.readerShowsImage("day"), "the grant covers another document in the folder")
        XCTAssertFalse(browser.anyAccessOffer.appears(within: 10), "no offer for it")
    }

    func test_LOCALFILES_4_1_offersNothingWhenNothingIsOutOfReach() throws {
        // Without the device sandbox, the simulator lets the app read every file, as in a granted folder.
        let readable = try DocumentBrowser.files([
            "Readable.md": Data("# Readable\n\nPeach orchard\n\n![photo](images/photo.png)\n".utf8),
            "images/photo.png": DocumentBrowser.photo(),
        ])
        readable.launchOpening("Readable.md")
        XCTAssertTrue(readable.readerShowsImage("photo"), "the reader shows the image")
        XCTAssertFalse(readable.anyAccessOffer.appears(within: 10), "no offer when the image is readable")
        readable.app.terminate()

        let plain = try DocumentBrowser.files(
            ["Plain.md": Data("# Plain\n\nQuince orchard, and no image.\n".utf8)],
            arguments: DocumentBrowser.deviceSandbox)
        plain.launchOpening("Plain.md")
        XCTAssertTrue(plain.readerShows("Quince orchard"))
        XCTAssertFalse(plain.anyAccessOffer.appears(within: 10), "no offer when nothing is referenced")
    }

    func test_LOCALFILES_8_1_offersOnlyTheFolderTheOwnerCouldGrant() throws {
        let browser = try DocumentBrowser.files(
            [
                "Notes/Trip.md": Data(
                    """
                    # Trip

                    Fig orchard

                    ![photo](images/photo.png)

                    ![device](/dev/null)

                    ![system](/System/Library/CoreServices/SystemVersion.plist)

                    """.utf8),
                "Notes/images/photo.png": DocumentBrowser.photo(),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Fig orchard"))
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 30), "the page offers access for the photo")
        // Once the page has settled, Notes, which holds the document and the photo, is the folder asked for.
        Thread.sleep(forTimeInterval: 5)
        browser.anyAccessOffer.tap()
        browser.assertAsksForAccess(to: "Notes", saying: DocumentBrowser.pageMessage(naming: "Notes"))
    }

    func test_LOCALFILES_11_1_loadsWhatAnotherFolderHoldsAndAsksAgainForTheRest() throws {
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Trip.md": Data(
                    "# Trip\n\nPlum orchard\n\n![photo](images/photo.png)\n\n![map](../Shared/map.png)\n".utf8),
                "Trips/Notes/images/photo.png": DocumentBrowser.photo(),
                "Trips/Shared/map.png": DocumentBrowser.photo(),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Plum orchard"))
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 30), "the page offers access")
        // Until the page notices the map too, the photo alone makes it ask for Notes.
        Thread.sleep(forTimeInterval: 5)
        browser.anyAccessOffer.tap()
        browser.assertAsksForAccess(to: "Trips", saying: DocumentBrowser.pageMessage(naming: "Trips"))
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Shared")
        // Notes holds the photo and not the map.
        browser.openInPicker("Notes", listing: "images")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShowsImage("photo"), "the photo in Notes shows: the grant is kept")
        XCTAssertFalse(browser.readerShowsImage("map", timeout: 1), "the map, in Shared, doesn't")
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 10), "the button stays, for the map")
        XCTAssertFalse(browser.app.alerts.firstMatch.exists, "and asks nothing until it is tapped")
        browser.anyAccessOffer.tap()
        browser.assertAsksForAccess(to: "Trips", saying: DocumentBrowser.pageMessage(naming: "Trips"))
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Shared")
        // The test's own folder contains Trips.
        browser.goUpInPicker(from: "Trips", to: browser.folder.lastPathComponent, listing: "Trips")
        browser.chooseFolderInPicker()
        XCTAssertTrue(browser.readerShowsImage("map"), "a folder that contains the one named serves the map")
        XCTAssertTrue(browser.readerShowsImage("photo", timeout: 5), "and the photo")
        XCTAssertTrue(browser.anyAccessOffer.staysAway(for: 5), "and the button is gone")
    }

    func test_LOCALFILES_12_1_hidesTheButtonWhileFinding() throws {
        let browser = try DocumentBrowser.files(
            [
                "Notes/Trip.md": Data("# Trip\n\nPear orchard\n\n![photo](images/photo.png)\n".utf8),
                "Notes/images/photo.png": DocumentBrowser.photo(),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Pear orchard"))
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 30), "the page offers access")
        browser.chooseFind()
        browser.app.assertSystem(.findField, "the system find bar opens", timeout: 10)
        XCTAssertTrue(browser.anyAccessOffer.disappears(within: 5), "the button hides with the find bar")
        browser.assertFinds("Pear", count: "1 of 1")
        XCTAssertFalse(browser.anyAccessOffer.exists, "and stays hidden while the owner finds")
        browser.closeFindBar()
        XCTAssertTrue(browser.anyAccessOffer.appears(within: 10), "the button is back once the bar closes")
    }

    func test_LOCALFILES_14_1_scrollsThePagesLastLineClearOfTheButton() throws {
        let paragraphs = (1...40).map { "Paragraph \($0) of a long page." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.files(
            [
                "Notes/Trip.md": Data(
                    "# Trip\n\n![photo](images/photo.png)\n\n\(paragraphs)\n\nPomelo orchard\n".utf8),
                "Notes/images/photo.png": DocumentBrowser.photo(),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Paragraph 1 of"))
        XCTAssertTrue(browser.accessOffer.appears(within: 30), "the page offers access")
        let last = browser.app.webViews.staticTexts["Pomelo orchard"].firstMatch
        XCTAssertTrue(last.appears(within: 10), "the page has its last line")
        XCTAssertGreaterThan(
            last.frame.minY, browser.app.windows.firstMatch.frame.maxY, "the page is longer than the screen")
        assertClearsTheButtonAtTheEnd(last, swipes: 6, in: browser)

        browser.chooseFind()
        browser.app.assertSystem(.findField, "the system find bar opens", timeout: 10)
        XCTAssertTrue(browser.accessOffer.disappears(within: 5), "the button hides with the find bar")
        browser.closeFindBar()
        XCTAssertTrue(browser.accessOffer.appears(within: 10), "the button is back once the bar closes")
        assertClearsTheButtonAtTheEnd(last, swipes: 2, in: browser)
    }

    /// The page also asks for the other app's folder itself, `Documents`, as if it were an image. On a device iOS keeps
    /// the app from seeing that it is a folder, and the owner could choose none that holds it.
    func test_LOCALFILES_15_1_asksForAFolderInAnotherAppsFolder() throws {
        let trip = """
            # Trip

            Guava orchard: [day one](<../Days/Day 1.md>)

            ![photo](../Shared/photo.png) ![top](../../../../Documents)

            """
        let browser = try DocumentBrowser.filesInAnotherAppsFolder(
            [
                "Trips/Notes/Trip.md": Data(trip.utf8),
                "Trips/Shared/photo.png": DocumentBrowser.photo(),
                "Trips/Days/Day 1.md": Data("# Day 1\n\nMango orchard\n".utf8),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Trip.md")
        XCTAssertTrue(browser.readerShows("Guava orchard"), "the reader shows Trip.md")
        assertOffersAccessAtTheBottom(in: browser)
        browser.accessOffer.tap()
        browser.assertAsksForAccess(to: "Trips", saying: DocumentBrowser.pageMessage(naming: "Trips"))
        browser.tapInAlert("Cancel")
        let link = browser.app.webViews.links["day one"].firstMatch
        XCTAssertTrue(link.appears(within: 10), "the page links to Day 1.md")
        link.tap()
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
    }

    /// Swipes the page up `swipes` times, which has to reach its end, and checks that `last`, its last
    /// line, rests in sight and above the `Allow Access` button.
    private func assertClearsTheButtonAtTheEnd(
        _ last: XCUIElement, swipes: Int, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let page = browser.app.webViews.firstMatch
        for _ in 0..<swipes { page.swipeUp() }
        // A page pulled past its end springs back: only where it comes to rest counts.
        Thread.sleep(forTimeInterval: 1)
        let text = last.frame
        let button = browser.accessOffer.frame
        XCTAssertGreaterThan(
            text.minY, browser.app.windows.firstMatch.frame.midY,
            "the last line is in sight, at the page's end: \(text)", file: file, line: line)
        XCTAssertLessThanOrEqual(
            text.maxY, button.minY, "the last line is above the button: \(text), \(button)", file: file, line: line)
    }

    /// Checks that the page shows its `Allow Access` button, at the bottom of the window, and has not
    /// asked in an alert or a sheet.
    private func assertOffersAccessAtTheBottom(
        in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let offer = browser.accessOffer
        XCTAssertTrue(
            offer.appears(within: 30),
            "a button reads Allow Access, and nothing more: \(browser.accessOfferLabels)", file: file, line: line)
        XCTAssertFalse(browser.app.alerts.firstMatch.appears(within: 1), "no alert", file: file, line: line)
        XCTAssertEqual(browser.app.sheets.count, 0, "no sheet, such as a confirmation dialog", file: file, line: line)
        let window = browser.app.windows.firstMatch.frame
        XCTAssertGreaterThan(offer.frame.minY, window.midY, "in the lower half: \(offer.frame)", file: file, line: line)
        XCTAssertLessThanOrEqual(
            window.maxY - offer.frame.maxY, 120, "at the bottom: \(offer.frame) in \(window)", file: file, line: line)
    }
}
