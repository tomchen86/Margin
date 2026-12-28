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
            "Clip.ts",
        ].map { "[\($0)](\($0))" }.joined(separator: " ")
        for name in ["Notes.md", "Other.md"] {
            try Data("# Lychees\n\n\(links)\n\n<p id=\"end\">Kiwi grove</p>\n".utf8).write(
                to: folder.appending(path: name))
        }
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
        #expect(reader.shownFile == nil && !reader.hasSource && reader.headings.isEmpty, "a message")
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

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        _ = try await reader.page.callJavaScript(
            "document.forms[0].requestSubmit(); return true", contentWorld: .defaultClient)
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

    private func open(grants: FolderGrants = FolderGrants(defaultsKey: nil)) async throws -> Reader {
        let reader = Reader(documentURL: folder.appending(path: "Notes.md"), grants: grants)
        try await reader.load()
        return reader
    }

    /// Takes the app's permission to read the file called `name`.
    private func lock(_ name: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.appending(path: name).path)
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

    private func expectDocument(_ name: String, in reader: Reader) async throws {
        #expect(reader.shownName == name && reader.shownFile != nil && reader.hasSource, "\(name) is a document")
        for _ in 0..<50 where reader.headings.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        #expect(reader.headings.map(\.text) == ["Lychees"], "with its heading")
    }

    /// Waits up to 10 s for `condition`, and for the reader to take note.
    private func wait(_ what: Comment, for condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(100)) }
        try #require(condition(), what)
        try await Task.sleep(for: .milliseconds(200))
    }
}
