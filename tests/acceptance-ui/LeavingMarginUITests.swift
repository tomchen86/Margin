import XCTest

/// docs/specs/links/spec.md, a page that would open the browser or another app by itself, through
/// the app's interface.
@MainActor
final class LeavingMarginUITests: XCTestCase {
    private static let browserApp = "com.apple.mobilesafari"
    private static let messagesApp = "com.apple.MobileSMS"

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Asking first

    func test_LINKS_19_1_asksBeforeAPageOpensTheBrowserByItself() throws {
        quitAtTheEnd(Self.browserApp)
        let ways = [
            ("click", Self.link(to: "click") + #"<script>document.getElementById("click").click()</script>"#),
            ("location", #"<script>location = "https://margin.invalid/location"</script>"#),
            ("refresh", #"<meta http-equiv="refresh" content="0; url=https://margin.invalid/refresh">"#),
            (
                "frame",
                #"<iframe srcdoc="<script>top.location = 'https://margin.invalid/frame'</script>"></iframe>"#
            ),
        ]
        let browser = try openPages(ways.map { ("\($0.0).html", "<p>Kumquat orchard, \($0.0)</p>\($0.1)") })
        for (way, _) in ways {
            XCTAssertTrue(browser.readerShows("Kumquat orchard, \(way)"), "the reader shows \(way).html")
            let alert = assertAsks(about: "https://margin.invalid/\(way)", in: browser)
            XCTAssertEqual(
                alert.buttons.allElementsBoundByIndex.map(\.label).sorted(), ["Cancel", "Open"],
                "the alert offers Cancel and Open, and nothing else")
            alert.buttons["Cancel"].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5), "Cancel closes the alert")
            assertStaysClosed(Self.browserApp, in: browser)
            XCTAssertTrue(
                browser.readerShows("Kumquat orchard, \(way)", timeout: 1), "the reader still shows \(way).html")
            browser.close()
        }
    }

    func test_LINKS_19_1_opensTheAppOnlyAfterOpen() throws {
        quitAtTheEnd(Self.messagesApp)
        let browser = try openPages([
            ("Page.html", #"<p>Kumquat orchard</p><script>location = "sms:5551234"</script>"#)
        ])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        let alert = assertAsks(about: "sms:5551234", in: browser)
        assertStaysClosed(Self.messagesApp, in: browser)
        alert.buttons["Open"].tap()
        assertOpens(Self.messagesApp, thenBackTo: browser)
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader still shows the document")
    }

    func test_LINKS_19_1_asksForAButtonTheOwnerTaps() throws {
        quitAtTheEnd(Self.browserApp)
        // A tap lets a page's script do more than it may by itself, such as click a link that asks
        // for a new window.
        let browser = try openPages([
            (
                "Clicks.html",
                "<p>Kumquat orchard</p>" + Self.link(to: "clicked", target: "_blank")
                    + #"<p><button onclick="document.getElementById('clicked').click()">Subscribe</button></p>"#
            ),
            (
                "Goes.html",
                "<p>Pomelo grove</p>"
                    + #"<p><button onclick="location = 'https://margin.invalid/gone'">Subscribe</button></p>"#
            ),
        ])
        for (text, address) in [("Kumquat orchard", "clicked"), ("Pomelo grove", "gone")] {
            XCTAssertTrue(browser.readerShows(text), "the reader shows the page")
            let button = browser.app.webViews.buttons["Subscribe"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "the page has the button")
            button.tap()
            let alert = assertAsks(about: "https://margin.invalid/\(address)", in: browser)
            assertStaysClosed(Self.browserApp, in: browser)
            alert.buttons["Cancel"].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5), "Cancel closes the alert")
            browser.close()
        }
    }

    // MARK: One question

    func test_LINKS_20_1_asksOneQuestionAtATimeAndDropsTheRest() throws {
        quitAtTheEnd(Self.messagesApp)
        quitAtTheEnd(Self.browserApp)
        let script = """
            <script>
            location = "sms:5551111";
            setTimeout(() => { location = "https://margin.invalid/second" }, 400);
            setTimeout(() => document.getElementById("third").click(), 800);
            </script>
            """
        let browser = try openPages([("Page.html", "<p>Kumquat orchard</p>" + Self.link(to: "third") + script)])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        assertAsks(about: "sms:5551111", in: browser)
        Thread.sleep(forTimeInterval: 3)
        let alert = assertAsks(about: "sms:5551111", in: browser)
        XCTAssertEqual(browser.app.alerts.count, 1, "one alert shows")
        alert.buttons["Open"].tap()
        assertOpens(Self.messagesApp, thenBackTo: browser)
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader still shows the document")
        assertAsksNoMore(in: browser)
        assertStaysClosed(Self.browserApp, in: browser)
    }

    func test_LINKS_20_1_asksNoMoreAfterCancelUntilThePageIsOpenedAgain() throws {
        quitAtTheEnd(Self.browserApp)
        let browser = try openPages(
            [
                (
                    "Page.html",
                    #"<p>Kumquat orchard</p><p><a href="https://margin.invalid/page">the <b>web</b></a></p>"#
                        + #"<p><a href="Other.md">the other one</a></p>"# + Self.link(to: "again")
                        + #"<script>setInterval(() => document.getElementById("again").click(), 1000)</script>"#
                )
            ], with: ["Other.md": "# Other\n\nMango orchard\n"])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        assertAsks(about: "https://margin.invalid/again", in: browser).buttons["Cancel"].tap()
        assertAsksNoMore(in: browser)
        assertStaysClosed(Self.browserApp, in: browser)

        let web = browser.app.webViews.links.matching(NSPredicate(format: "label BEGINSWITH 'the web'")).firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 10), "the page has the link to the web")
        web.tap()
        assertOpens(Self.browserApp, thenBackTo: browser)
        assertAsksNoMore(in: browser)

        browser.app.webViews.links["the other one"].firstMatch.tap()
        XCTAssertTrue(browser.readerShows("Mango orchard"), "the reader shows Other.md")
        let goBack = browser.app.buttons["Go Back"].firstMatch
        XCTAssertTrue(goBack.waitForExistence(timeout: 10), "Go Back appears")
        goBack.tap()
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "back on Page.html")
        assertAsks(about: "https://margin.invalid/again", in: browser)
    }

    func test_LINKS_20_1_asksNoMoreWhenThePageLoadsItselfAgain() throws {
        quitAtTheEnd(Self.browserApp)
        // `window.name` outlives a load, so it counts them, by one page or by two in turn.
        let page = { (address: String, next: String) in
            """
            <p>Kumquat orchard</p>
            <script>
            window.name = Number(window.name) + 1;
            document.write("<p>Load " + window.name + "</p>");
            location = "https://margin.invalid/\(address)";
            setTimeout(() => { \(next) }, 2000);
            </script>
            """
        }
        let browser = try openPages(
            [
                ("Reload.html", page("reload", "location.reload()")),
                ("First.html", page("first", #"location = "Second.html""#)),
            ], with: ["Second.html": "<!doctype html>" + page("second", #"location = "First.html""#)])
        for address in ["reload", "first"] {
            assertAsks(about: "https://margin.invalid/\(address)", in: browser).buttons["Cancel"].tap()
            let load = browser.app.webViews.staticTexts["Load 4"].firstMatch
            let deadline = Date.now.addingTimeInterval(30)
            repeat {
                XCTAssertEqual(browser.app.alerts.count, 0, "no alert asks again")
                Thread.sleep(forTimeInterval: 0.5)
            } while !load.exists && Date.now < deadline
            XCTAssertTrue(load.exists, "the page has loaded itself again and again")
            assertAsksNoMore(in: browser)
            assertStaysClosed(Self.browserApp, in: browser)
            browser.close()
        }
    }

    // MARK: Windows and forms

    func test_LINKS_22_1_opensNothingForAScriptsWindowOrAForm() throws {
        quitAtTheEnd(Self.browserApp)
        let browser = try openPages([
            (
                "Page.html",
                "<p>Kumquat orchard</p>"
                    + #"<p><button onclick="window.open('https://margin.invalid/window')">Preview</button></p>"#
                    + #"<form action="https://margin.invalid/form"><button name="q" value="1">Send</button></form>"#
            )
        ])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        for name in ["Preview", "Send"] {
            browser.app.webViews.buttons[name].firstMatch.tap()
            assertStaysClosed(Self.browserApp, in: browser)
            XCTAssertFalse(browser.app.alerts.firstMatch.exists, "no alert asks after \(name)")
            XCTAssertTrue(browser.readerShows("Kumquat orchard", timeout: 1), "the reader still shows the document")
        }
    }

    // MARK: Helpers

    /// A link to `https://margin.invalid/<path>` for a script to click, found by the id `path`.
    private static func link(to path: String, target: String = "_self") -> String {
        #"<p><a id="\#(path)" href="https://margin.invalid/\#(path)" target="\#(target)">a link</a></p>"#
    }

    /// Opens the first of `pages`, each a name and an HTML page's body, with `files` beside them;
    /// each time the test closes a page, the next one opens.
    private func openPages(_ pages: [(name: String, body: String)], with files: [String: String] = [:]) throws
        -> DocumentBrowser
    {
        let html = Dictionary(
            uniqueKeysWithValues: pages.map { ($0.name, "<!doctype html><title>Kumquats</title>\n\($0.body)\n") })
        let browser = try DocumentBrowser.files(files.merging(html) { $1 })
        browser.launchOpening(pages.map(\.name))
        return browser
    }

    /// Checks that the alert asks whether the page may open exactly `address`, and returns it.
    @discardableResult
    private func assertAsks(
        about address: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let alert = browser.app.alerts["Open another app?"].firstMatch
        XCTAssertTrue(
            alert.waitForExistence(timeout: 30), "the app asks before the page opens \(address)", file: file,
            line: line)
        let message = "This page wants to open “\(address)”."
        XCTAssertTrue(
            alert.staticTexts[message].exists,
            "the alert reads \(message): \(alert.staticTexts.allElementsBoundByIndex.map(\.label))", file: file,
            line: line)
        return alert
    }

    /// Checks that no alert shows for 5 s.
    private func assertAsksNoMore(in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            browser.app.alerts.firstMatch.waitForNonExistence(timeout: 5), "the alert closes", file: file, line: line)
        XCTAssertFalse(
            browser.app.alerts.firstMatch.waitForExistence(timeout: 5), "no alert asks again", file: file, line: line)
    }

    /// Checks that the app `bundleIdentifier` does not come to the front within 3 s, and Margin stays.
    private func assertStaysClosed(
        _ bundleIdentifier: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        XCTAssertFalse(
            app.wait(for: .runningForeground, timeout: 3), "\(bundleIdentifier) does not open", file: file, line: line)
        XCTAssertEqual(browser.app.state, .runningForeground, "Margin stays", file: file, line: line)
    }

    /// Checks that the app `bundleIdentifier` comes to the front, then quits it and brings Margin
    /// back. It quits first, so Margin comes back without waiting on it (#128).
    private func assertOpens(
        _ bundleIdentifier: String, thenBackTo browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        XCTAssertTrue(
            app.wait(for: .runningForeground, timeout: 30), "\(bundleIdentifier) opens", file: file, line: line)
        app.terminate()
        browser.app.activate()
    }

    /// Quits the app `bundleIdentifier` when the test ends, pass or fail, so that neither the next
    /// test nor a retry of this one starts with it in front (#128).
    private func quitAtTheEnd(_ bundleIdentifier: String) {
        addTeardownBlock {
            let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
            if app.state != .notRunning { app.terminate() }
        }
    }
}
