import Foundation
import Testing

@testable import MarginReader

/// How the reader's `margin://` handler answers a page load for a file a link leads to.
@Suite struct LinkedFileTests {
    let grants = FolderGrants(defaultsKey: "LinkedFileTests.grants")

    @Test(arguments: [
        ("Other.md", LinkedFile.document(.markdown)), ("Page.HTM", .document(.html)), ("Page.xhtml", .document(.html)),
        ("notes.txt", .document(.text)),
        ("data.json", .document(.text)), ("config.yaml", .document(.text)), ("feed.xml", .document(.text)),
        ("main.swift", .document(.text)), ("photo.png", .media), ("diagram.svg", .media), ("paper.pdf", .media),
        ("clip.mp4", .media), ("song.mp3", .media), ("archive.zip", .unshowable), ("no-extension", .unshowable),
    ])
    func sortsFilesByHowALinkShowsThem(_ name: String, _ kind: LinkedFile) {
        #expect(LinkedFile(URL(filePath: "/tmp/\(name)")) == kind)
    }

    @Test func servesALinkedFileAsAPageOfItsKind() throws {
        let folder = try Self.folder()
        let document = folder.appending(path: "Notes.md")
        try Data("# Notes".utf8).write(to: document)
        try Data("Plain <papaya>".utf8).write(to: folder.appending(path: "notes.txt"))
        try Data([0x50, 0x4B, 0x05, 0x06]).write(to: folder.appending(path: "archive.zip"))
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: folder.appending(path: "photo.png"))

        let text = try page("notes.txt", in: folder, document: document)
        #expect(String(decoding: text.data, as: UTF8.self).contains("Plain &lt;papaya&gt;"))
        #expect(!text.isMessage)

        let image = try page("photo.png", in: folder, document: document)
        #expect(image.mimeType == "image/png")
        #expect(image.data == Data([0x89, 0x50, 0x4E, 0x47]))

        let archive = try page("archive.zip", in: folder, document: document)
        #expect(archive.isMessage)
        #expect(String(decoding: archive.data, as: UTF8.self).contains("Margin can’t show “archive.zip”."))

        let missing = try page("missing.md", in: folder, document: document)
        #expect(missing.isMessage)
        #expect(String(decoding: missing.data, as: UTF8.self).contains("Margin can’t find “missing.md”."))
    }

    /// A stream's packets are 188 bytes long and start with a G, as a text can, and so can a line of a text now and
    /// then.
    @Test func tellsATransportStreamFromTypeScript() {
        let file = URL(filePath: "/tmp/index.TS")
        let packet = Data([0x47, 0x1F, 0xFF, 0x10]) + Data(repeating: 0xFF, count: 184)
        let stream = Data(repeatElement(packet, count: 40).joined())
        for data in [stream, stream.prefix(188 * 5 + 7), (Data([0]) + stream).dropFirst()] {
            #expect(LinkedFile(file, holding: data) == .media, "\(data.count) bytes")
        }
        let code = Data(repeatElement(Data("Generics.of<Guava>()\n".utf8), count: 200).joined())
        for data in [
            Data(), Data("Guava.grow()".utf8), code, packet + code, stream.dropFirst(), stream.prefix(188 * 3),
        ] {
            #expect(LinkedFile(file, holding: data) == .document(.text), "\(data.count) bytes")
        }
        #expect(LinkedFile(URL(filePath: "/tmp/clip.mp4"), holding: code) == .media, "only a .ts file is looked at")
    }

    /// Told no type, WebKit would show the file's bytes, on a page of its own or in a document's `<audio>`.
    @Test(arguments: [
        ("Birdsong.caf", "audio/x-caf"), ("Birdsong.AIFC", "audio/aiff"), ("Birdsong.m4b", "audio/x-m4b"),
    ])
    func namesTheTypeOfAudioThatIOSNamesNoneFor(_ name: String, _ type: String) throws {
        let folder = try Self.folder()
        let document = folder.appending(path: "Notes.md")
        try Data("caff".utf8).write(to: folder.appending(path: name))
        #expect(try page(name, in: folder, document: document).mimeType == type)
        let audio = try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: folder.appending(path: name)), documentURL: document, grants: grants)
        #expect(audio.mimeType == type)
    }

    /// The page in place of a file that WebKit can't show, at the file's address. A page can go there itself, so it
    /// says the same of a file that isn't there, and it takes no document's place.
    @Test func saysItCantShowAFileWithoutLookingAtIt() throws {
        let folder = try Self.folder()
        let document = folder.appending(path: "Notes.md")
        try Data("# Notes".utf8).write(to: document)
        func answer(_ name: String) throws -> ReaderSchemeHandler.Resource {
            try ReaderSchemeHandler.contents(
                of: ReaderScheme.pageURL(
                    for: folder.appending(path: name), query: ReaderScheme.unshowableQuery), documentURL: document,
                grants: grants, asPage: true)
        }
        let message = try answer("Clip.mpg")
        #expect(message.isMessage)
        #expect(String(decoding: message.data, as: UTF8.self).contains("Margin can’t show “Clip.mpg”."))
        #expect(try !answer("Notes.md").isMessage)
    }

    @Test func leavesAMissingFileAPageLoadsAnError() throws {
        let folder = try Self.folder()
        let document = folder.appending(path: "Notes.md")
        let url = ReaderScheme.pageURL(for: folder.appending(path: "missing.png"))
        #expect(throws: (any Error).self) {
            try ReaderSchemeHandler.contents(of: url, documentURL: document, grants: grants)
        }
    }

    @Test func remembersWhichPagesAreMessages() throws {
        let messages = MessagePages()
        let file = URL(filePath: "/tmp/Other.md")
        let page = ReaderScheme.pageURL(for: file)
        let source = ReaderScheme.pageURL(for: file, showingSource: true)
        #expect(!messages.contains(page) && !messages.hasShownFile(of: page), "no link has led to it")
        messages.record(page, isMessage: true)
        #expect(messages.contains(try #require(URL(string: "\(page)#end"))) && !messages.hasShownFile(of: page))
        messages.record(page, isMessage: false)
        messages.record(source, isMessage: true)
        #expect(!messages.contains(page) && messages.contains(source), "each has its own answer")
        #expect(messages.hasShownFile(of: try #require(URL(string: "\(page)?step=2"))), "at another address")
        #expect(!messages.hasShownFile(of: ReaderScheme.pageURL(for: URL(filePath: "/tmp"))), "another file")
    }

    @Test func comparesPagesApartFromTheirFragments() throws {
        let page = try #require(URL(string: "margin://file/tmp/Other.md#deep"))
        #expect(ReaderScheme.sameResource(page, try #require(URL(string: "margin://file/tmp/Other.md"))))
        #expect(!ReaderScheme.sameResource(page, try #require(URL(string: "margin://file/tmp/Other.md?source"))))
    }

    private func page(_ name: String, in folder: URL, document: URL) throws -> ReaderSchemeHandler.Resource {
        try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: folder.appending(path: name)), documentURL: document, grants: grants,
            asPage: true)
    }

    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
