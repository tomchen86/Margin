import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What the reader says of a page, new or brought back: that belongs to the page, and not to its file, its address or
/// the number of pages before it, which another page can share. And what `Try Again` puts in a message's place. A
/// script's click stands for a tap, but for the one test that says so.
@MainActor
@Suite struct HistoryTests {
    let folder = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString, directoryHint: .isDirectory)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let links = [
            "Notes.md", "Other.md", "archive.zip", "#lychees", "#end", "Notes.md#end", "Other.md#end", "Poster.psd",
            "Clip.ts", "Page.html#end",
        ].map { "[\($0)](\($0))" }.joined(separator: " ")
        for name in ["Notes.md", "Other.md"] {
            try Data("# Lychees\n\n\(links)\n\n<p id=\"end\">Kiwi grove</p>\n".utf8).write(
                to: folder.appending(path: name))
        }
        let page =
            "<!doctype html><a href=\"#end\">end</a> <a href=\"Other.md\">other</a><p id=\"end\">Kiwi grove</p>\n"
        try Data(page.utf8).write(to: folder.appending(path: "Page.html"))
        try Data([0x50, 0x4B, 0x05, 0x06]).write(to: folder.appending(path: "archive.zip"))
        // Eight packets of a film without a picture. WebKit shows neither that nor a file of Photoshop's.
        let packet = Data([0x47, 0x1F, 0xFF, 0x10]) + Data(repeating: 0xFF, count: 184)
        for name in ["Poster.psd", "Clip.ts"] {
            try Data(repeatElement(packet, count: 8).joined()).write(to: folder.appending(path: name))
        }
    }

    @Test func aHeadingInThePlaceOfAMessageIsNone() async throws {
        let reader = try await open()
        try await follow("archive.zip", in: reader)
        try await expectMessage(in: reader)
        try await goBack(in: reader)
        try await expectDocument("Notes", in: reader)
        // It adds a page to go back to, in the place the message had.
        try await follow("#end", in: reader)
        try await expectDocument("Notes", in: reader)
    }

    /// Here the heading has the message's address too, with as many pages before it.
    @Test func aHeadingAtAMessagesAddressIsNone() async throws {
        let reader = try await open()
        try await follow("Other.md", in: reader)
        try lock("Notes.md")
        try await follow("Notes.md#end", in: reader)
        #expect(reader.shownFile == nil, "a message")
        for name in ["Other", "Notes"] {
            try await goBack(in: reader)
            try await expectDocument(name, in: reader)
        }
        for heading in ["#lychees", "#end"] {
            try await follow(heading, in: reader)
            try await expectDocument("Notes", in: reader)
        }
    }

    /// `Notes.md` and `Notes.md#end` are two places on one page. WebKit goes from one to the other without a new page,
    /// also once the page has been read anew at one of them.
    @Test func aMessageIsOneWhereverOnItsPageTheOwnerIs() async throws {
        let reader = try await open()
        try await follow("#end", in: reader)
        try await follow("Other.md", in: reader)
        try await goBack(in: reader)
        try lock("Notes.md")
        // As WebKit does when it has let go of the page by the time the owner is back.
        try await reader.reload()
        try await expectMessage(in: reader)
        try await goBack(in: reader)
        try await expectMessage(in: reader)
        // WebKit brings the page back at its top, where it hadn't come.
        for (item, name) in [(reader.page.backForwardList.forwardList.last, "Other"), (nil, "Notes")] {
            reader.page.load(try #require(item ?? reader.page.backForwardList.backList.first))
            try await wait("\(name) is back") { reader.shownName == name && !reader.page.isLoading }
        }
        try await expectMessage(in: reader)

        try unlock("Notes.md")
        try await tryAgain(in: reader)
        try await wait("Try Again shows what there is") { reader.shownFile != nil }
        try await expectDocument("Notes", in: reader)
        try await follow("Other.md", in: reader)
        try await goBack(in: reader)
        try await expectDocument("Notes", in: reader)
    }

    @Test func aDocumentIsOneWhereverOnItsPageTheOwnerIs() async throws {
        let reader = try await open()
        try await follow("#end", in: reader)
        try lock("Notes.md")
        try await reader.reload()
        try await goBack(in: reader)
        try unlock("Notes.md")
        try await reader.reload()
        try await expectDocument("Notes", in: reader)
        reader.page.load(try #require(reader.page.backForwardList.forwardList.first))
        try await wait("the page is at its end again") { reader.canGoBack && !reader.page.isLoading }
        try await expectDocument("Notes", in: reader)
    }

    /// When a script goes through the history, WebKit's list is at the next page before its load has begun, and the
    /// reader can look at the page shown in between. Here both have one address.
    @Test func aPageOnItsWayIsNotWhatTheOneShownIs() async throws {
        let reader = try await open()
        try await follow("Other.md", in: reader)
        try lock("Notes.md")
        try await follow("Notes.md", in: reader)
        try await expectMessage(in: reader)
        for steps in [-2, 2] {
            _ = try await reader.page.callJavaScript("history.go(steps); return true", arguments: ["steps": steps])
            let start = ContinuousClock.now
            while start.duration(to: .now) < .milliseconds(500) {
                reader.update()
                await Task.yield()
            }
            try await wait("the page is back") { reader.canGoBack == (steps > 0) && !reader.page.isLoading }
            if steps > 0 { try await expectMessage(in: reader) } else { try await expectDocument("Notes", in: reader) }
        }
    }

    /// The page shown can change its address by itself in that moment, and the place is still not its own.
    @Test func aPageThatChangesItsAddressMarksNoPlaceButItsOwn() async throws {
        let reader = try await open()
        try await follow("archive.zip", in: reader)
        try await goBack(in: reader)
        _ = try await reader.page.callJavaScript(
            """
            const turns = new MessageChannel();
            let turn = 0;
            turns.port1.onmessage = () => {
              if (turn++ === 60) return;
              history.replaceState(null, "", `#${turn}`);
              turns.port2.postMessage(null);
            };
            history.forward();
            turns.port2.postMessage(null);
            return true;
            """)
        try await wait("the message is back") { reader.shownName == "archive" && !reader.page.isLoading }
        try await expectMessage(in: reader)
    }

    /// WebKit asks about a frame's answer as about the page's, and doesn't say whose it is. It shows a stylesheet in a
    /// frame, where a link to one leads to a message.
    @Test func aFramesAnswerIsNotThePages() async throws {
        let page = folder.appending(path: "Page.html")
        let style = ReaderScheme.pageURL(for: folder.appending(path: "Style.css"))
        try Data("p { color: red }".utf8).write(to: folder.appending(path: "Style.css"))
        try Data("<!doctype html><iframe src=\"Style.css\"></iframe>".utf8).write(to: page)
        let grants = FolderGrants(defaultsKey: nil)
        var configuration = WebPage.Configuration()
        configuration.urlSchemeHandlers[try #require(URLScheme(ReaderScheme.name))] = ReaderSchemeHandler(
            documentURL: page, grants: grants, onlyTheDocument: false, messages: MessagePages(), gate: Gate(),
            outOfReach: { _, _, _ in })
        let listener = Listener()
        let asked = WebPage(configuration: configuration, navigationDecider: listener)
        for address in [style, ReaderScheme.pageURL(for: page)] {
            asked.load(URLRequest(url: address))
            try await wait("\(address) has come") { asked.url == address && !asked.isLoading }
        }
        let answers = listener.answers.filter { $0.response.url == style }
        try #require(answers.map { ReaderSchemeHandler.Resource.isMessage($0.response) } == [true, false])

        let navigation = Navigation(documentURL: page, grants: grants, messages: MessagePages())
        navigation.noteLoad(of: style)
        for answer in answers { _ = await LinkDecider(navigation: navigation).decidePolicy(for: answer) }
        #expect(navigation.isMessage == true)
    }

    /// Lets a page go anywhere, and keeps what WebKit asks about.
    private final class Listener: WebPage.NavigationDeciding {
        var answers: [WebPage.NavigationResponse] = []

        func decidePolicy(for response: WebPage.NavigationResponse) async -> WKNavigationResponsePolicy {
            answers.append(response)
            return .allow
        }
    }

    /// By then the reader's last answer for the file is a message, in place of its source, or for its page at a heading.
    /// WebKit on iOS 26 still shows the document, by the answer it has kept for that address, and doesn't ask for the
    /// file again. On macOS 27 it does.
    @Test(arguments: [true, false])
    func aDocumentStaysOneOnceALaterAnswerIsAMessage(_ showingSource: Bool) async throws {
        let reader = try await open("Page.html")
        try await follow("#end", in: reader)
        if !showingSource { try await follow("Other.md", in: reader) }
        try lock("Page.html")
        if showingSource {
            try await reader.showSource(true)
        } else {
            try await follow("Page.html#end", in: reader)
        }
        try await expectMessage(in: reader)
        reader.page.load(try #require(reader.page.backForwardList.backList.first))
        try await wait("the page is at its top") { !reader.canGoBack && !reader.page.isLoading }
        if try await showsMessage(in: reader) {
            try await expectMessage(in: reader)
        } else {
            try await expectDocument("Page", headings: [], in: reader)
        }
    }

    /// The page shown can stop the load of another, or of itself, once the reader has answered that with a message. An
    /// HTML page can then change its address by itself, and the reader looks at it anew.
    @Test func anAnswerThatNoPageComesOfChangesNothing() async throws {
        let reader = try await open()
        reader.navigation.isMessage = true
        _ = try await reader.page.callJavaScript("history.pushState(null, '', '#end'); return true")
        try await wait("the page has a place to go back to") { reader.canGoBack }
        try await expectDocument("Notes", in: reader)
    }

    /// By then the file is a message on a later page, and later still a document again.
    @Test func aDocumentStaysOneOnceItsFileIsAMessage() async throws {
        let reader = try await open()
        let notes = folder.appending(path: "Notes.md")
        for permissions in [0, 0o644] {
            try await follow("Other.md", in: reader)
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: notes.path)
            try await follow("Notes.md", in: reader)
            #expect((reader.shownFile == nil) == (permissions == 0))
            for name in ["Other", "Notes"] {
                try await goBack(in: reader)
                try await expectDocument(name, in: reader)
            }
        }
    }

    /// The wait for a page the owner went back to never ends where that is another place on the page shown, and to give
    /// it up stopped the next load once.
    @Test func aLinkLeadsOnAfterGoingBackWithinThePage() async throws {
        let reader = try await open()
        try await follow("#end", in: reader)
        try await goBack(in: reader)
        // As a tap, which begins the next wait.
        reader.navigation.tappedForNewWindow = ReaderScheme.pageURL(for: folder.appending(path: "Other.md"))
        try await follow("Other.md", in: reader)
        #expect(reader.shownName == "Other")
    }

    /// The app itself loads the file of a tapped link once the owner has granted its folder, and WebKit then turns out not
    /// to show it.
    @Test func theMessageForAGrantedFileIsAPageOfItsOwn() async throws {
        let grants = FolderGrants(defaultsKey: nil)
        let reader = try await open(grants: grants)
        try grants.grant(folder)
        let poster = folder.appending(path: "Poster.psd")
        let link = Reader.LinkOutOfReach(file: poster, folder: folder, page: ReaderScheme.pageURL(for: poster))
        try await reader.reload(for: link)
        try await wait("the message shows") { reader.shownName == "Poster" && reader.shownFile == nil }
        try await goBack(in: reader)
        try await expectDocument("Notes", in: reader)
    }

    // MARK: Try Again

    /// What a tapped link leads to once the file can be read, or that WebKit can't show it, takes the message's place in
    /// the history, and shows from its top or at the heading the link names, however far down the message was.
    @Test(arguments: ["Other.md", "Other.md#end", "Poster.psd", "Clip.ts"])
    func tryAgainPutsTheFileInTheMessagesPlace(_ address: String) async throws {
        let grants = FolderGrants(defaultsKey: nil)
        let reader = try await open(grants: grants)
        // No folder is left to ask for then.
        try grants.grant(folder)
        let name = address.replacing("#end", with: "")
        let file = folder.appending(path: name)
        if name == "Other.md" {
            let text = String(repeating: "Kumquat orchard\n\n", count: 300)
            try Data("# Lychees\n\n\(text)<p id=\"end\">Kiwi grove</p>\n\n\(text)".utf8).write(to: file)
        }
        try lock(name)
        try await follow(address, in: reader)
        #expect(reader.shownFile == nil && reader.page.url?.query() == nil, "it can't be opened")
        _ = try await reader.page.callJavaScript(
            "document.body.style.height = '5000px'; scrollTo(0, 2000); return true", contentWorld: .defaultClient)
        try await Task.sleep(for: .milliseconds(200))

        try unlock(name)
        try await tryAgain(in: reader)
        try await wait("Try Again shows what there is") {
            name == "Other.md" ? reader.shownFile != nil : reader.page.url?.query() == ReaderScheme.unshowableQuery
        }
        // Time to go to a place on it.
        try await Task.sleep(for: .milliseconds(500))
        let place = try await reader.page.callJavaScript(
            "return [scrollY, document.getElementById('end')?.getBoundingClientRect().top ?? 0]",
            contentWorld: .defaultClient)
        let (scrolled, end) = try #require((place as? [Double]).map { ($0[0], $0[1]) })
        if address.contains("#") {
            #expect(scrolled > 0 && abs(end) < 200, "at the heading: \(scrolled), \(end)")
        } else {
            #expect(scrolled == 0, "from its top")
        }
        #expect(reader.page.backForwardList.backList.count == 1)
        try await goBack(in: reader)
        try await expectDocument("Notes", in: reader)
    }

    // MARK: Helpers

    private func open(_ name: String = "Notes.md", grants: FolderGrants = FolderGrants(defaultsKey: nil)) async throws
        -> Reader
    {
        let reader = Reader(documentURL: folder.appending(path: name), grants: grants)
        try await reader.load()
        return reader
    }

    /// Takes the app's permission to read the file called `name`.
    private func lock(_ name: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.appending(path: name).path)
    }

    private func unlock(_ name: String) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o644], ofItemAtPath: folder.appending(path: name).path)
    }

    /// Clicks the page's link to `address`, and waits for the page it leads to.
    private func follow(_ address: String, in reader: Reader) async throws {
        let pages = reader.page.backForwardList.backList.count
        _ = try await reader.page.callJavaScript(
            "document.querySelector(`a[href=\"${address}\"]`).click(); return true", arguments: ["address": address])
        try await wait("the link to \(address) leads there") {
            reader.page.backForwardList.backList.count > pages && !reader.page.isLoading
        }
    }

    private func goBack(in reader: Reader) async throws {
        let pages = reader.page.backForwardList.backList.count
        reader.goBack()
        try await wait("Go Back leads back") {
            reader.page.backForwardList.backList.count < pages && !reader.page.isLoading
        }
    }

    private func tryAgain(in reader: Reader) async throws {
        _ = try await reader.page.callJavaScript(
            "document.forms[0].requestSubmit(); return true", contentWorld: .defaultClient)
    }

    private func expectDocument(_ name: String, headings: [String] = ["Lychees"], in reader: Reader) async throws {
        #expect(try await !showsMessage(in: reader), "\(name) shows")
        #expect(reader.shownName == name && reader.shownFile != nil && reader.hasSource, "\(name) is a document")
        for _ in 0..<50 where reader.headings.count < headings.count {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(reader.headings.map(\.text) == headings, "with its headings")
    }

    private func expectMessage(in reader: Reader) async throws {
        #expect(try await showsMessage(in: reader), "a message shows")
        #expect(reader.shownFile == nil && !reader.hasSource && reader.headings.isEmpty, "a message has no commands")
    }

    private func showsMessage(in reader: Reader) async throws -> Bool {
        try await reader.page.callJavaScript(
            "return document.querySelector('p.message') !== null", contentWorld: .defaultClient) as? Bool ?? false
    }

    /// Waits up to 10 s for `condition`, and for the reader to take note.
    private func wait(_ what: Comment, for condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(100)) }
        try #require(condition(), what)
        try await Task.sleep(for: .milliseconds(200))
    }
}
