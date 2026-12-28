import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What the reader says of a page, new or brought back: that belongs to the page, and not to its file, its address or
/// the number of pages before it, which another page can share. A script's click stands for a tap, but for the one test
/// that says so.
@MainActor
@Suite struct HistoryTests {
    let folder = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString, directoryHint: .isDirectory)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let links = ["Notes.md", "Other.md", "archive.zip", "#lychees", "#end", "Notes.md#end"].map { "[\($0)](\($0))" }
            .joined(separator: " ")
        for name in ["Notes.md", "Other.md"] {
            try Data("# Lychees\n\n\(links)\n\n<p id=\"end\">Kiwi grove</p>\n".utf8).write(
                to: folder.appending(path: name))
        }
        try Data([0x50, 0x4B, 0x05, 0x06]).write(to: folder.appending(path: "archive.zip"))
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

    // MARK: Helpers

    private func open() async throws -> Reader {
        let reader = Reader(documentURL: folder.appending(path: "Notes.md"), grants: FolderGrants(defaultsKey: nil))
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
