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
            ("click", Self.link(to: "click") + Self.click("click")),
            ("location", #"<script>location = "https://margin.invalid/location"</script>"#),
            ("refresh", #"<meta http-equiv="refresh" content="0; url=https://margin.invalid/refresh">"#),
            (
                "frame",
                #"<iframe srcdoc="<script>top.location = 'https://margin.invalid/frame'</script>"></iframe>"#
            ),
        ]
        let browser = try openPages(ways.map { ("\($0.0).html", "<p>Kumquat orchard, \($0.0)</p>\($0.1)") })
        for (way, _) in ways {
            let alert = assertAsks(about: "https://margin.invalid/\(way)", in: browser)
            XCTAssertEqual(
                alert.buttons.allElementsBoundByIndex.map(\.label).sorted(), ["Cancel", "Open"],
                "the alert offers Cancel and Open, and nothing else")
            browser.tapInAlert("Cancel")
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
        let alert = assertAsks(about: "sms:5551234", in: browser)
        assertStaysClosed(Self.messagesApp, in: browser)
        alert.buttons["Open"].tap()
        assertOpens(Self.messagesApp, thenBackTo: browser)
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader still shows the document")
    }

    func test_LINKS_19_1_asksWhenAScriptAnswersATap() throws {
        quitAtTheEnd(Self.browserApp)
        // A tap lets a page's script do more than it may by itself, such as click a link that asks
        // for a new window.
        let pages = [
            (
                "clicked",
                Self.link(to: "clicked", target: "_blank")
                    + #"<p><button onclick="document.getElementById('clicked').click()">Subscribe</button></p>"#
            ),
            ("gone", Self.button("Subscribe", #"location = 'https://margin.invalid/gone'"#)),
            (
                "instead",
                #"<p><a href="https://margin.invalid/shown" onclick="event.preventDefault(); "#
                    + #"location = 'https://margin.invalid/instead'">Subscribe</a></p>"#
            ),
        ]
        let browser = try openPages(pages.map { ("\($0.0).html", "<p>Kumquat orchard, \($0.0)</p>\($0.1)") })
        for (address, _) in pages {
            XCTAssertTrue(browser.readerShows("Kumquat orchard, \(address)"), "the reader shows \(address).html")
            // The first two are buttons, the last a link.
            browser.app.webViews.descendants(matching: address == "instead" ? .link : .button)["Subscribe"].firstMatch
                .tap()
            assertAsks(about: "https://margin.invalid/\(address)", in: browser)
            assertStaysClosed(Self.browserApp, in: browser)
            browser.tapInAlert("Cancel")
            browser.close()
        }
    }

    func test_LINKS_19_1_showsWhereAnAddressLeads() throws {
        let long = "https://margin.invalid/caf%C3%A9?" + String(repeating: "x", count: 400)
        let browser = try openPages([
            (
                "Long.html",
                #"<script>location = "https://apple.com:login@margin.invalid/café?" + "x".repeat(400)</script>"#
            ),
            ("Mail.html", #"<script>location = "mailto:kiwi@margin.invalid"</script>"#),
        ])
        assertAsks(about: long.prefix(300) + "…", in: browser)
        browser.tapInAlert("Cancel")
        browser.close()
        assertAsks(about: "mailto:kiwi@margin.invalid", in: browser)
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
                        + #"<p><a href="Second.html">the second one</a></p>"# + Self.link(to: "again")
                        + Self.clickEverySecond("again")
                )
            ],
            with: [
                "Second.html": "<!doctype html><p>Pomelo grove</p>" + Self.link(to: "second") + Self.click("second")
            ])
        // Open answers this question only: the next time the page tries, the app asks again.
        assertAsks(about: "https://margin.invalid/again", in: browser).buttons["Open"].tap()
        assertOpens(Self.browserApp, thenBackTo: browser)
        assertAsks(about: "https://margin.invalid/again", in: browser)
        browser.tapInAlert("Cancel")
        assertAsksNoMore(in: browser)
        assertStaysClosed(Self.browserApp, in: browser)

        let web = browser.app.webViews.links.matching(NSPredicate(format: "label BEGINSWITH 'the web'")).firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 10), "the page has the link to the web")
        web.tap()
        assertOpens(Self.browserApp, thenBackTo: browser)
        assertAsksNoMore(in: browser)

        // A page the owner opens by a link may ask, and so may one they go back to.
        browser.app.webViews.links["the second one"].firstMatch.tap()
        assertAsks(about: "https://margin.invalid/second", in: browser)
        browser.tapInAlert("Cancel")
        XCTAssertTrue(browser.readerShows("Pomelo grove"), "the reader shows Second.html")
        let goBack = browser.app.buttons["Go Back"].firstMatch
        XCTAssertTrue(goBack.waitForExistence(timeout: 10), "Go Back appears")
        goBack.tap()
        assertAsks(about: "https://margin.invalid/again", in: browser)
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "back on Page.html")
    }

    func test_LINKS_20_1_asksNoMoreWhenThePageLoadsItselfAgain() throws {
        quitAtTheEnd(Self.browserApp)
        // The page says how many times it has shown: `window.name` outlives a load. `pageshow` comes
        // also when WebKit brings the page back as it was, without a load.
        let page = { (address: String, next: String) in
            """
            <p id="count"></p>\(Self.link(to: address))<p><a id="next" href="Refresh.html">a link</a></p>
            <script>
            addEventListener("pageshow", () => {
              window.name = Number(window.name) + 1;
              document.getElementById("count").textContent = "Shown " + window.name;
              document.getElementById("\(address)").click();
              setTimeout(() => { \(next) }, 2000);
            });
            </script>
            """
        }
        // The owner reaches Reload.html by a link: a page asked for once, not each time it loads.
        let browser = try openPages(
            [
                ("Start.html", #"<p><a href="Reload.html">start</a></p>"#),
                ("History.html", page("history", #"location = "Back.html""#)),
                ("Click.html", page("click", #"document.getElementById("next").click()"#)),
            ],
            with: [
                "Reload.html": "<!doctype html>" + page("reload", "location.reload()"),
                "Back.html": "<!doctype html>" + Self.link(to: "back")
                    + """
                    <script>
                    onload = () => {
                      document.getElementById("back").click();
                      setTimeout(() => history.back(), 1000);
                    };
                    </script>
                    """,
                "Refresh.html": #"<!doctype html><meta http-equiv="refresh" content="1; url=Click.html">"#,
            ])
        let start = browser.app.webViews.links["start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 30), "the reader shows Start.html")
        start.tap()
        for address in ["reload", "history", "click"] {
            assertAsks(about: "https://margin.invalid/\(address)", in: browser)
            browser.tapInAlert("Cancel")
            // The page went on behind the alert too, so the count starts here.
            var times = 0
            for _ in 1...3 { times = assertShowsAgainWithoutAsking(after: times, in: browser) }
            assertStaysClosed(Self.browserApp, in: browser)
            browser.close()
        }
    }

    func test_LINKS_20_1_asksNothingBesideOrAfterTheAlertOfALink() throws {
        quitAtTheEnd(Self.browserApp)
        let browser = try openPageLinkingOutOfReach(
            extra: Self.link(to: "again") + Self.clickEverySecond("again"))
        assertAsks(about: "https://margin.invalid/again", in: browser)
        browser.tapInAlert("Cancel")
        assertAsksNoMore(in: browser)
        // The tap shows no page yet, only the alert that asks for the folder.
        browser.app.webViews.links["day one"].firstMatch.tap()
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        Thread.sleep(forTimeInterval: 3)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        XCTAssertEqual(browser.app.alerts.count, 1, "one alert shows")
        browser.tapInAlert("Cancel")
        assertAsksNoMore(in: browser)
        assertStaysClosed(Self.browserApp, in: browser)
    }

    func test_LINKS_20_1_dropsWhatAPageTriesUnderTheAlertOfALink() throws {
        quitAtTheEnd(Self.browserApp)
        let browser = try openPageLinkingOutOfReach(extra: Self.late(after: 4))
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        browser.app.webViews.links["day one"].firstMatch.tap()
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        assertStaysClosed(Self.browserApp, in: browser)
        Thread.sleep(forTimeInterval: 2)
        browser.assertAsksForAccess(to: "Day 1.md", saying: DocumentBrowser.linkMessage(naming: "Trips"))
        XCTAssertEqual(browser.app.alerts.count, 1, "one alert shows")
        browser.tapInAlert("Cancel")
        assertAsksNoMore(in: browser)
        assertStaysClosed(Self.browserApp, in: browser)
    }

    func test_LINKS_20_1_dropsWhatAPageTriesUnderTheFolderPicker() throws {
        quitAtTheEnd(Self.browserApp)
        let browser = try openPageLinkingOutOfReach(extra: Self.late(after: 20))
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        browser.app.webViews.links["day one"].firstMatch.tap()
        let tapped = Date.now
        browser.tapInAlert("Choose Folder")
        browser.assertPickerShows("Trips", listing: "Days")
        Thread.sleep(until: tapped.addingTimeInterval(20))
        assertStaysClosed(Self.browserApp, in: browser)
        XCTAssertEqual(browser.app.alerts.count, 0, "no alert shows over the folder picker")
        browser.swipePickerAway()
        assertAsksNoMore(in: browser)
        assertStaysClosed(Self.browserApp, in: browser)
    }

    func test_LINKS_20_1_dropsWhatAPageTriesUnderTheShareSheet() throws {
        quitAtTheEnd(Self.browserApp)
        let browser = try openPages([
            (
                "Page.html",
                "<p>Kumquat orchard</p>" + Self.link(to: "late")
                    + Self.button("Later", "setTimeout(() => document.getElementById('late').click(), 20000)")
            )
        ])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        browser.app.webViews.buttons["Later"].firstMatch.tap()
        let tapped = Date.now
        browser.app.buttons["More"].firstMatch.tap()
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "the More menu offers Share")
        share.tap()
        browser.assertShareSheetOpens()
        Thread.sleep(until: tapped.addingTimeInterval(20))
        assertStaysClosed(Self.browserApp, in: browser)
        XCTAssertEqual(browser.app.alerts.count, 0, "no alert shows over the share sheet")
        browser.closeShareSheet()
        assertAsksNoMore(in: browser)
        assertStaysClosed(Self.browserApp, in: browser)
    }

    // MARK: What a page can't open

    func test_LINKS_22_1_opensNothingForAScriptsWindowOrAForm() throws {
        quitAtTheEnd(Self.browserApp)
        let browser = try openPages([
            (
                "Page.html",
                "<p>Kumquat orchard</p>" + Self.link(to: "blank", target: "_blank") + Self.click("blank")
                    + Self.button("Preview", "window.open('https://margin.invalid/window')")
                    + #"<form action="https://margin.invalid/form"><button name="q" value="1">Send</button></form>"#
            )
        ])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        assertOpensNothing(Self.browserApp, "as the page loads", in: browser)
        for name in ["Preview", "Send"] {
            browser.app.webViews.buttons[name].firstMatch.tap()
            assertOpensNothing(Self.browserApp, "after \(name)", in: browser)
        }
    }

    func test_LINKS_22_1_opensNothingForAFileThePageMade() throws {
        quitAtTheEnd(Self.browserApp)
        let script = """
            <script>
            const made = URL.createObjectURL(new Blob(["Persimmon"], { type: "text/plain" }));
            function save(address) {
              const link = document.createElement("a");
              link.href = address;
              link.download = "list.txt";
              link.click();
            }
            </script>
            """
        let browser = try openPages([
            (
                "Page.html",
                "<p>Kumquat orchard</p>" + script + Self.button("Download", "save(made)")
                    + Self.button("Export", "save('data:text/plain,Persimmon')")
                    + Self.button("Preview", "location = made") + Self.subscribe
            )
        ])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        for name in ["Download", "Export", "Preview"] {
            browser.app.webViews.buttons[name].firstMatch.tap()
            assertOpensNothing(Self.browserApp, "after \(name)", in: browser)
        }
        browser.app.webViews.buttons["Subscribe"].firstMatch.tap()
        assertAsks(about: "https://margin.invalid/subscribe", in: browser)
    }

    func test_LINKS_22_1_opensNothingForAFrameThatGoesToAnApp() throws {
        quitAtTheEnd(Self.messagesApp)
        let browser = try openPages([
            (
                "Page.html",
                #"<p>Kumquat orchard</p><iframe src="sms:5551234"></iframe>"#
                    + #"<iframe srcdoc="<script>location = 'sms:5555678'</script>"></iframe>"# + Self.subscribe
            )
        ])
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        assertOpensNothing(Self.messagesApp, "for a frame", in: browser)
        browser.app.webViews.buttons["Subscribe"].firstMatch.tap()
        assertAsks(about: "https://margin.invalid/subscribe", in: browser)
    }

    // MARK: Helpers

    /// A link to `https://margin.invalid/<path>` for a script to click, found by the id `path`.
    private static func link(to path: String, target: String = "_self") -> String {
        #"<p><a id="\#(path)" href="https://margin.invalid/\#(path)" target="\#(target)">a link</a></p>"#
    }

    /// A script that clicks the element with `id` as the page loads.
    private static func click(_ id: String) -> String {
        #"<script>document.getElementById("\#(id)").click()</script>"#
    }

    /// A script that clicks the element with `id` every second, but not in the 2 s after a tap on the page. WebKit
    /// lets a page's next click stop what a tap on its link has begun, and Margin doesn't begin it again, so a click in
    /// the first moments after the tap would leave the test without the page or the alert the tap leads to.
    private static func clickEverySecond(_ id: String) -> String {
        """
        <script>
        let tapped = -Infinity;
        addEventListener("click", (event) => { if (event.isTrusted) tapped = performance.now() }, true);
        setInterval(() => {
          if (performance.now() - tapped > 2000) document.getElementById("\(id)").click();
        }, 1000);
        </script>
        """
    }

    /// A link to `https://margin.invalid/late` that a script clicks `seconds` after a click on the
    /// link ``openPageLinkingOutOfReach(extra:)`` gives its page.
    private static func late(after seconds: Int) -> String {
        link(to: "late")
            + """
            <script>
            document.getElementById("day").addEventListener("click", () => {
              setTimeout(() => document.getElementById("late").click(), \(seconds * 1000));
            });
            </script>
            """
    }

    /// A button titled `title` whose tap runs `script`.
    private static func button(_ title: String, _ script: String) -> String {
        #"<p><button onclick="\#(script)">\#(title)</button></p>"#
    }

    /// The button `Subscribe`, whose script goes to `https://margin.invalid/subscribe`.
    private static let subscribe = button("Subscribe", "location = 'https://margin.invalid/subscribe'")

    /// Opens the first of `pages`, each a name and an HTML page's body, with `files` beside them;
    /// each time the test closes a page, the next one opens.
    private func openPages(
        _ pages: [(name: String, body: String)], with files: [String: String] = [:], arguments: [String] = []
    ) throws -> DocumentBrowser {
        let html = Dictionary(
            uniqueKeysWithValues: pages.map {
                ($0.name, "<!doctype html><meta charset=\"utf-8\"><title>Kumquats</title>\n\($0.body)\n")
            })
        let browser = try DocumentBrowser.files(files.merging(html) { $1 }, arguments: arguments)
        browser.launchOpening(pages.map(\.name))
        return browser
    }

    /// Opens `Trips/Notes/Page.html`, with files read as on a device: it holds `extra` and the link
    /// `day one` to `../Days/Day 1.md`, out of reach.
    private func openPageLinkingOutOfReach(extra: String) throws -> DocumentBrowser {
        try openPages(
            [
                (
                    "Trips/Notes/Page.html",
                    #"<p>Kumquat orchard</p><p><a id="day" href="../Days/Day 1.md">day one</a></p>"# + extra
                )
            ], with: ["Trips/Days/Day 1.md": "# Day 1\n\nMango orchard\n"], arguments: DocumentBrowser.deviceSandbox)
    }

    /// Checks that the alert asks whether the page may open an address, shown as `address`, and
    /// returns the alert.
    @discardableResult
    private func assertAsks(
        about address: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let alert = browser.app.alerts["Open in another app?"].firstMatch
        XCTAssertTrue(
            alert.waitForExistence(timeout: 30), "the app asks before the page opens \(address)", file: file,
            line: line)
        let message = "This page wants to open “\(address)”."
        let texts = alert.staticTexts.allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(texts.contains(message), "the alert reads \(message): \(texts)", file: file, line: line)
        return alert
    }

    /// Checks that no alert shows for 5 s.
    private func assertAsksNoMore(in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(
            browser.app.alerts.firstMatch.waitForExistence(timeout: 5), "no alert asks again", file: file, line: line)
    }

    /// Waits until the page says it has shown more than `times` times, checks that no alert shows
    /// meanwhile, and returns how many times it says.
    private func assertShowsAgainWithoutAsking(
        after times: Int, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) -> Int {
        let count = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Shown '"))
            .firstMatch
        let deadline = Date.now.addingTimeInterval(30)
        repeat {
            XCTAssertEqual(browser.app.alerts.count, 0, "no alert asks again", file: file, line: line)
            // One snapshot, which throws rather than failing the test when the page changes under it.
            if let label = try? count.snapshot().label, let shown = Int(label.dropFirst("Shown ".count)),
                shown > times
            {
                return shown
            }
            Thread.sleep(forTimeInterval: 0.5)
        } while Date.now < deadline
        XCTFail("the page shows itself again and again, more than \(times) times", file: file, line: line)
        return times
    }

    /// Checks that the app `bundleIdentifier` does not come to the front within 5 s, and Margin stays.
    private func assertStaysClosed(
        _ bundleIdentifier: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        XCTAssertFalse(
            app.wait(for: .runningForeground, timeout: 5), "\(bundleIdentifier) does not open", file: file, line: line)
        XCTAssertEqual(browser.app.state, .runningForeground, "Margin stays", file: file, line: line)
    }

    /// Checks that within 5 s neither the app `bundleIdentifier` opens nor an alert asks, `when`
    /// something happened, and that the reader still shows the document.
    private func assertOpensNothing(
        _ bundleIdentifier: String, _ when: String, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        assertStaysClosed(bundleIdentifier, in: browser, file: file, line: line)
        XCTAssertFalse(browser.app.alerts.firstMatch.exists, "no alert asks \(when)", file: file, line: line)
        XCTAssertTrue(
            browser.readerShows("Kumquat orchard", timeout: 1), "the reader still shows the document \(when)",
            file: file, line: line)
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
