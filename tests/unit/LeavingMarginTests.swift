import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What a page's script can and can't do to leave Margin: which addresses the reader asks about, what the
/// question shows, and how long pages stay silent once the owner has said no. A test's script clicks and goes
/// as a page's own does; no test can tap, so one that needs the owner's tap has a script's click count as one
/// (``Shown/countAsTap(_:)``). `Locked.html`, with no permissions, stands for a file iOS keeps out of reach.
@MainActor
@Suite struct LeavingMarginTests {
    let folder = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString, directoryHint: .isDirectory)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["Page.html", "Other.html", "Locked.html"] {
            try Data(
                """
                <!doctype html><p>Kiwi grove</p><a id="out" href="https://margin.invalid/click">out</a>
                <a id="blank" href="https://margin.invalid/blank" target="_blank">blank</a>
                <a id="other" href="Other.html">other</a><a id="locked" href="Locked.html">locked</a>
                <p id="end">End</p>
                """.utf8
            ).write(to: folder.appending(path: name))
        }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0], ofItemAtPath: folder.appending(path: "Locked.html").path)
    }

    // MARK: The address

    @Test(arguments: [
        ("https://apple.com:login@margin.invalid/caf%C3%A9?x", "https://margin.invalid/caf%C3%A9?x"),
        ("https://apple.com@margin.invalid", "https://margin.invalid"),
        ("https://apple.com%2F@margin.invalid:8080/a@b", "https://margin.invalid:8080/a@b"),
        ("ssh://www.apple.com@margin.invalid/", "ssh://margin.invalid/"),
        ("https://margin.invalid/@apple.com", "https://margin.invalid/@apple.com"),
        ("https://margin.invalid?to=@apple.com", "https://margin.invalid?to=@apple.com"),
        ("https://margin.invalid#@apple.com", "https://margin.invalid#@apple.com"),
        ("mailto:kiwi@margin.invalid", "mailto:kiwi@margin.invalid"),
        ("sms:5551234", "sms:5551234"), ("app:x//kiwi@margin.invalid", "app:x//kiwi@margin.invalid"),
    ])
    func showsTheSiteAndNoLogin(_ address: String, _ shown: String) throws {
        #expect(Reader.shownAddress(try #require(URL(string: address))) == shown)
    }

    @Test func cutsAnAddressAfter300Characters() throws {
        let site = "https://margin.invalid/"
        let fits = site + String(repeating: "x", count: 300 - site.count)
        #expect(Reader.shownAddress(try #require(URL(string: fits))) == fits)
        #expect(Reader.shownAddress(try #require(URL(string: fits + "y"))) == fits + "…")
        let withLogin = fits.replacing("https://", with: "https://kiwi:login@")
        #expect(Reader.shownAddress(try #require(URL(string: withLogin))) == fits, "the login doesn't count")
    }

    /// The address the app hands to the system after `Open` is the one it was asked about.
    @Test func asksAboutTheWholeAddress() async throws {
        let shown = try await open()
        try await shown.run(#"location = "https://apple.com:login@margin.invalid/café?" + "x".repeat(400)"#)
        try await shown.wait("the page asks") { !shown.asked.isEmpty }
        let whole = "https://apple.com:login@margin.invalid/caf%C3%A9?" + String(repeating: "x", count: 400)
        #expect(shown.asked == [whole] && shown.opened.isEmpty)
    }

    // MARK: What a script goes to

    /// WebKit gives a button number to the owner's tap alone, whatever event a script makes.
    @Test(arguments: [
        "out.click()", #"location = "https://margin.invalid/click""#,
        #"open("https://margin.invalid/click", "_self")"#, "out.dispatchEvent(new Event('click', { bubbles: true }))",
        "out.dispatchEvent(new MouseEvent('click', { bubbles: true, detail: 1, button: 0, buttons: 1, view: window }))",
        "out.dispatchEvent(new MouseEvent('click', { bubbles: true, detail: 1, button: 1, buttons: 4, view: window }))",
        """
        out.dispatchEvent(new PointerEvent('click',
          { bubbles: true, detail: 1, button: 0, buttons: 1, pointerId: 1, pointerType: 'touch', isPrimary: true }))
        """,
        "document.head.insertAdjacentHTML('beforeend', '<meta http-equiv=refresh content=\"0; url=sms:5551234\">')",
        """
        const frame = document.createElement("iframe");
        frame.srcdoc = "<script>top.location = 'https://margin.invalid/frame'</" + "script>";
        document.body.append(frame);
        """,
    ])
    func asksAboutWhatAScriptDoes(_ script: String) async throws {
        let shown = try await open()
        try await shown.run(script)
        try await shown.wait("the page asks after \(script)") { !shown.asked.isEmpty }
        #expect(shown.asked.count == 1 && shown.opened.isEmpty, "\(shown.asked), \(shown.opened)")
    }

    @Test func nothingComesOfAFormOrOfWhatOnlyThePageCanUse() async throws {
        let shown = try await open()
        for script in [
            "const form = document.createElement('form'); form.action = out.href; document.body.append(form); form.submit()",
            "document.forms[0].method = 'post'; document.forms[0].requestSubmit()",
            "const file = URL.createObjectURL(new Blob(['x'])); out.href = file; out.click(); location = file",
            "out.download = 'x.txt'; out.click(); out.href = 'data:text/plain,x'; out.click(); location = out.href",
            "const frame = document.createElement('iframe'); frame.src = 'sms:5551234'; document.body.append(frame)",
        ] {
            try await shown.run(script)
            try await Task.sleep(for: .milliseconds(300))
            #expect(shown.asked.isEmpty && shown.opened.isEmpty, "\(script): \(shown.asked), \(shown.opened)")
        }
        try await shown.run("location = 'sms:5551234'")
        try await shown.wait("the page can still ask") { !shown.asked.isEmpty }
        #expect(shown.asked == ["sms:5551234"])
    }

    @Test func aReaderForASharedFileAsksAndOpensNothing() async throws {
        let shown = Shown(Reader(sharedFile: folder.appending(path: "Page.html")), answers: false)
        try await shown.reader.load()
        try await shown.run("out.click(); location = 'sms:5551234'")
        try await Task.sleep(for: .milliseconds(300))
        #expect(shown.reader.shownName == "Page")
    }

    // MARK: The silence

    /// A page that loads itself again, goes elsewhere, or goes back by its script isn't one the owner asked
    /// for, and neither are the app's own loads of the page shown.
    @Test func staysSilentForEveryPageTheOwnerDidNotAskFor() async throws {
        let shown = try await open()
        shown.reader.stopAsking()
        try await shown.expectSilence("the page itself")
        try await shown.loadAgain()
        try await shown.expectSilence("a page that loads itself again")
        try await shown.run("location.hash = 'end'")
        try await shown.expectSilence("a heading of the page")
        try await shown.run("other.click()")
        try await shown.wait("the script's link leads there") { shown.reader.shownName == "Other" }
        try await shown.expectSilence("a page a script went to")
        try await shown.run("history.back()")
        try await shown.wait("the script goes back") { shown.reader.shownName == "Page" }
        try await shown.expectSilence("a page a script went back to")
        try await shown.reader.reload()
        try await shown.expectSilence("the page once a folder is granted")
        try await shown.reader.showSource(true)
        try await shown.reader.showSource(false)
        try await shown.expectSilence("the page after its source")
    }

    @Test func aPageTheOwnerGoesBackToAsksAgain() async throws {
        let shown = try await open()
        try await shown.run("other.click()")
        try await shown.wait("the link leads to Other.html") { shown.reader.shownName == "Other" }
        shown.reader.stopAsking()
        try await shown.expectSilence("Other.html")
        shown.reader.goBack()
        try await shown.wait("Page.html is back") { shown.reader.shownName == "Page" }
        try await shown.expectQuestion("the page the owner went back to")
    }

    /// Going back to another place on the page shown brings no page, also when a script gave that place an address of
    /// its own.
    @Test(arguments: ["location.hash = 'end'", "history.pushState(null, '', 'Fake.html')"])
    func thePageItselfStaysSilentWhenTheOwnerGoesBackOnIt(_ goesOn: String) async throws {
        let shown = try await open()
        shown.reader.stopAsking()
        try await shown.run(goesOn)
        try await shown.wait("the page adds a place to go back to") { shown.reader.canGoBack }
        shown.reader.goBack()
        try await shown.wait("the page is back at its top") { !shown.reader.canGoBack }
        try await shown.expectSilence("the page")
        try await shown.loadAgain()
        try await shown.expectSilence("the page once it has loaded itself again")
    }

    /// A load of the page's own can overtake the one of `Go Back` before WebKit asks about that, which then gives the
    /// news of the one for those of the other.
    @Test func aPageThatOvertakesGoBackStaysSilent() async throws {
        let shown = try await open()
        try await shown.loadAgain(by: "other.click()")
        shown.reader.stopAsking()
        shown.reader.goBack()
        try await shown.loadAgain(by: "other.href = 'Other.html?again'; other.click()")
        #expect(shown.reader.page.url?.query() == "again", "the page's own load came first")
        try await shown.expectSilence("a page that came in place of the one the owner went back to")
    }

    /// The page shown can stop the load of a page the owner tapped a link to, before it starts. Whatever comes then
    /// is the script's doing, be it that very page.
    @Test(arguments: [
        ("location.hash = 'end'", "location.reload()"), ("window.stop()", "location.hash = 'end'; location.reload()"),
        ("window.stop()", "location = 'Other.html'"),
    ])
    func aPageThatStopsTheOneTheOwnerAskedForStaysSilent(_ stops: String, _ goesOn: String) async throws {
        let shown = try await open()
        shown.reader.stopAsking()
        shown.countAsTap("Other.html")
        try await shown.run("other.click(); \(stops)")
        try await shown.loadAgain(by: goesOn)
        try await shown.expectSilence("what the page loads itself")
    }

    /// iOS keeps the file behind a tapped link out of reach, and the owner cancels the alert that asks for its folder
    /// or chooses another. However the page shown, at a heading, loads again after that, it stays silent.
    @Test(arguments: ["reload", "form", "another folder", "the file itself"])
    func aFileOutOfReachEndsNoSilence(_ next: String) async throws {
        let grants = FolderGrants(defaultsKey: nil)
        let shown = try await open(grants: grants)
        var asked: Reader.LinkOutOfReach?
        shown.reader.askForFolder = { asked = $0 }
        shown.reader.stopAsking()
        try await shown.run("location.hash = 'end'")
        shown.countAsTap("Locked.html")
        try await shown.run("locked.click()")
        try await shown.wait("the app asks for the folder of the tapped link's file") { asked != nil }
        switch next {
        case "reload": try await shown.loadAgain()
        case "form":
            try await shown.run("out.insertAdjacentHTML('afterend', `<form id=post method=post action='#end'></form>`)")
            try await shown.loadAgain(by: "post.submit()")
        case "another folder":
            let photos = folder.appending(path: "Photos", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
            try grants.grant(photos)
            try await shown.reader.reload(for: asked)
        default:
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o644], ofItemAtPath: folder.appending(path: "Locked.html").path)
            try await shown.loadAgain(by: "location = 'Locked.html'")
        }
        try await shown.expectSilence("the page after its link led nowhere: \(next)")
    }

    /// WebKit's news of the page end with each load that fails.
    @Test func aPageTheOwnerAsksForAfterLoadsThatFailedAsksAgain() async throws {
        let shown = try await open()
        var failed = 0
        shown.reader.askForFolder = { _ in failed += 1 }
        for load in 1...3 {
            shown.countAsTap("Locked.html")
            try await shown.run("locked.click()")
            try await shown.wait("the file is out of reach") { failed == load }
        }
        shown.reader.stopAsking()
        shown.countAsTap("Other.html")
        try await shown.run("other.click()")
        try await shown.wait("the link leads to Other.html") { shown.reader.shownName == "Other" }
        try await shown.expectQuestion("the page the owner asked for")
    }

    @Test func aLinksFileAsksOnceItsFolderIsGranted() async throws {
        let grants = FolderGrants(defaultsKey: nil)
        let shown = try await open(grants: grants)
        shown.reader.stopAsking()
        try grants.grant(folder)
        let other = folder.appending(path: "Other.html")
        try await shown.reader.reload(
            for: Reader.LinkOutOfReach(file: other, folder: folder, page: ReaderScheme.pageURL(for: other)))
        #expect(shown.reader.shownName == "Other")
        try await shown.expectQuestion("the file of the link the owner tapped")
    }

    /// The message in place of a file WebKit can't show is a page of its own, and no less the one the owner asked for.
    @Test func theMessageForAFileTheOwnerTappedEndsTheSilence() async throws {
        try Data("8BPS".utf8).write(to: folder.appending(path: "Poster.psd"))
        for isTap in [true, false] {
            let shown = try await open()
            shown.reader.stopAsking()
            if isTap { shown.countAsTap("Poster.psd") }
            try await shown.run("other.href = 'Poster.psd'; other.click()")
            try await shown.wait("the message shows") { shown.reader.shownName == "Poster" }
            #expect(shown.reader.shownFile == nil && shown.reader.canGoBack)
            #expect(shown.reader.navigation.isSilent != isTap)
        }
    }

    /// The page the owner tapped a link to can try as soon as it starts, before it has loaded.
    @Test func aPageTheOwnerAskedForAsksFromItsFirstMoment() async throws {
        try Data(
            #"<!doctype html><a id="out" href="https://margin.invalid/click"></a><script>out.click()</script>"#.utf8
        ).write(to: folder.appending(path: "Eager.html"))
        for _ in 1...5 {
            let shown = try await open()
            shown.reader.stopAsking()
            shown.countAsTap("Eager.html")
            try await shown.run("other.href = 'Eager.html'; other.click()")
            try await shown.wait("the page asks") { !shown.asked.isEmpty }
        }
    }

    /// While the page the owner asked for is still on its way, the page shown stays silent, also when it takes
    /// that one's address or goes on to another page.
    @Test(arguments: ["replaceState", "pushState"])
    func aPageCantPassForTheOneTheOwnerAskedFor(_ way: String) async throws {
        let shown = try await open()
        shown.reader.stopAsking()
        shown.countAsTap("Other.html")
        try await shown.run("other.click(); history.\(way)(null, '', 'Other.html'); out.click()")
        try await shown.expectSilence("the page under another's address")
        try await shown.run("location = 'Page.html'")
        try await shown.wait("it goes to another page") { shown.reader.shownName == "Page" }
        try await shown.expectSilence("the page it went to")
    }

    /// The page the owner leaves tries just before the next one comes, as when a finger lifts off its link, under that
    /// one's address and once it has kept it from coming before.
    @Test func aTryOfThePageTheOwnerLeavesDoesNotOutlastIt() async throws {
        let shown = try await open()
        shown.reader.stopAsking()
        shown.countAsTap("Other.html")
        try await shown.run("other.click(); window.stop(); history.replaceState(null, '', 'Other.html')")
        shown.countAsTap("Other.html")
        try await shown.loadAgain(by: "out.click(); setTimeout(() => other.click(), 10)")
        try await Task.sleep(for: .milliseconds(300))
        #expect(shown.asked.isEmpty, "the page shown now didn't try")
        try await shown.expectQuestion("the page the owner asked for")
    }

    /// A try for a new window seldom stops the load of the page the owner asked for once that has started. It takes a
    /// while here, so some of these come just before that page does. If one does stop it, the owner taps again.
    @Test func aTryForANewWindowDoesNotOutlastItsPage() async throws {
        try Data(String(repeating: "Kiwi grove\n", count: 300_000).utf8).write(to: folder.appending(path: "Long.txt"))
        let shown = try await open()
        let navigation = shown.reader.navigation
        shown.reader.stopAsking()
        for _ in 1...5 where shown.reader.shownName != "Long" {
            var hasStarted = false
            let news = Task {
                for try await event in shown.reader.page.navigations where event == .startedProvisionalNavigation {
                    hasStarted = true
                    return
                }
            }
            defer { news.cancel() }
            shown.countAsTap("Long.txt")
            try await shown.run("other.href = 'Long.txt'; other.click()")
            for _ in 0..<1000 where !hasStarted { try await Task.sleep(for: .milliseconds(5)) }
            try #require(hasStarted, "the load of Long.txt starts")
            for _ in 0..<500 where shown.reader.shownName != "Long" {
                // Not waited for: WebKit may never answer a call whose page goes away in that moment.
                Task { try? await shown.run("blank.click()") }
                try await Task.sleep(for: .milliseconds(5))
            }
        }
        try await shown.wait("the link leads to Long.txt") { shown.reader.shownName == "Long" }
        try await Task.sleep(for: .milliseconds(300))
        #expect(!navigation.isSilent, "the page the owner asked for is here")
        #expect(shown.asked.isEmpty, "that page didn't try")
    }

    /// The page's try stops the load of the page the owner asked for before it starts, and a blank page comes instead.
    @Test func aBlankPageDoesNotPassForTheOneTheOwnerAskedFor() async throws {
        let shown = try await open()
        shown.reader.stopAsking()
        shown.countAsTap("Other.html")
        try await shown.run("other.click(); out.click(); setTimeout(() => { location = 'about:blank' }, 1)")
        try await shown.wait("the blank page comes") { shown.reader.page.url?.scheme == "about" }
        try await Task.sleep(for: .milliseconds(300))
        #expect(shown.reader.navigation.isSilent && shown.asked.isEmpty)
    }

    @Test func eachOfTheOwnersTapsEndsTheSilenceOnce() async throws {
        let shown = try await open()
        shown.reader.stopAsking()
        shown.countAsTap("Other.html")
        try await shown.run("other.click()")
        try await shown.wait("the link leads to Other.html") { shown.reader.shownName == "Other" }
        try await shown.expectQuestion("the page the owner asked for")
        shown.reader.stopAsking()
        try await shown.loadAgain()
        try await shown.expectSilence("the page once it has loaded itself again")
    }

    /// Going back within the page brings no page, so the wait for one goes on until the document closes.
    @Test func aWaitThatNeverEndsGoesWithItsReader() async throws {
        weak var navigation: Navigation?
        do {
            let shown = try await open()
            try await shown.run("location.hash = 'end'")
            try await shown.wait("the page adds a place to go back to") { shown.reader.canGoBack }
            shown.reader.goBack()
            navigation = shown.reader.navigation
        }
        for _ in 0..<50 where navigation != nil { try await Task.sleep(for: .milliseconds(100)) }
        #expect(navigation == nil)
    }

    // MARK: Helpers

    private func open(grants: FolderGrants = FolderGrants(defaultsKey: nil)) async throws -> Shown {
        let shown = Shown(Reader(documentURL: folder.appending(path: "Page.html"), grants: grants))
        try await shown.reader.load()
        return shown
    }

    /// A reader, the addresses it asked about, and those it handed to the system.
    @MainActor
    final class Shown {
        let reader: Reader
        var asked: [String] = []
        var opened: [String] = []

        init(_ reader: Reader, answers: Bool = true) {
            self.reader = reader
            guard answers else { return }
            reader.askToOpen = { [weak self] in self?.asked.append($0.absoluteString) }
            reader.openExternally = { [weak self] in self?.opened.append($0.absoluteString) }
        }

        func run(_ script: String) async throws {
            _ = try await reader.page.callJavaScript("\(script); return true")
        }

        /// Has the page's `script` load the page anew, or another page, and waits for it.
        func loadAgain(by script: String = "location.reload()") async throws {
            try await run("window.isOld = true; \(script)")
            for _ in 0..<100 {
                try await Task.sleep(for: .milliseconds(100))
                if (try? await reader.page.callJavaScript("return window.isOld !== true")) as? Bool == true { return }
            }
            Issue.record("the page loads again by \(script)")
        }

        /// Has the next click on a link to `file`, beside the document, count as the owner's tap, as the app's own load
        /// of a tapped link that asks for a new window does.
        func countAsTap(_ file: String) {
            let file = reader.documentURL.deletingLastPathComponent().appending(path: file)
            reader.navigation.tappedForNewWindow = ReaderScheme.pageURL(for: file)
        }

        /// Waits up to 10 s for `condition`.
        func wait(_ what: Comment, for condition: () -> Bool) async throws {
            for _ in 0..<100 {
                if condition(), !reader.page.isLoading { return }
                try await Task.sleep(for: .milliseconds(100))
            }
            Issue.record(what)
        }

        /// Checks that `page` asks about nothing it goes to by itself.
        func expectSilence(_ page: Comment, sourceLocation: SourceLocation = #_sourceLocation) async throws {
            try await wait("the page has loaded") { true }
            asked = []
            for script in ["out.click()", "location = 'sms:5551234'", "blank.click()"] { try await run(script) }
            try await Task.sleep(for: .milliseconds(400))
            #expect(asked.isEmpty && opened.isEmpty, page, sourceLocation: sourceLocation)
        }

        /// Checks that `page` asks about an address it goes to by itself.
        func expectQuestion(_ page: Comment, sourceLocation: SourceLocation = #_sourceLocation) async throws {
            asked = []
            try await run("out.click()")
            try await wait(page) { !asked.isEmpty }
            #expect(asked == ["https://margin.invalid/click"] && opened.isEmpty, page, sourceLocation: sourceLocation)
        }
    }
}
