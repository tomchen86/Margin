import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What the reader's `margin://` handler answers, and what it can't serve.
@Suite struct ReaderSchemeTests {
    let document = URL(filePath: "/tmp/Folder with spaces/Notes 筆記.md")
    let grants = FolderGrants(defaultsKey: "ReaderSchemeTests.grants")

    @Test func pageURLRoundTripsPathsWithSpacesAndNonASCII() {
        let url = ReaderScheme.pageURL(for: document)
        #expect(url.scheme == "margin")
        #expect(url.host() == "file")
        #expect(ReaderScheme.isPage(url, of: document))
        #expect(!ReaderScheme.isPage(ReaderScheme.pageURL(for: URL(filePath: "/tmp/Other.md")), of: document))
    }

    @Test func servesTheBundledStylesheet() throws {
        let resource = try ReaderSchemeHandler.contents(
            of: ReaderScheme.appURL("text.css"), documentURL: document, grants: grants)
        #expect(resource.mimeType == "text/css")
        #expect(resource.textEncoding == "utf-8")
        #expect(String(decoding: resource.data, as: UTF8.self).contains("pre.text"))
    }

    @Test(arguments: [
        "margin://app/", "margin://app/missing.css", "margin://app/Web/text.css", "margin://app/../Info.plist",
        "margin://app/%2E%2E/Info.plist", "margin://app/fonts/", "margin://app/fonts/../text.css",
        "margin://app/fonts/x/KaTeX_Main-Regular.woff2", "margin://file/tmp/Other.md", "margin://elsewhere/text.css",
    ])
    func refusesWhatItCannotServe(_ request: String) throws {
        let url = try #require(URL(string: request))
        #expect(throws: (any Error).self) {
            try ReaderSchemeHandler.contents(of: url, documentURL: document, grants: grants)
        }
    }

    @Test func servesKaTeXsFontsFromTheirFolder() throws {
        let font = try ReaderSchemeHandler.contents(
            of: ReaderScheme.appURL("fonts/KaTeX_Main-Regular.woff2"), documentURL: document, grants: grants)
        #expect(font.data.starts(with: Data("wOF2".utf8)))
        #expect(font.textEncoding == nil, "a font has no text encoding")
    }

    @Test func servesAFileNextToTheDocumentAsItIs() throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder.appending(path: "images"), withIntermediateDirectories: true)
        let image = folder.appending(path: "images/my photo.svg")
        try Data("<svg xmlns='http://www.w3.org/2000/svg'/>".utf8).write(to: image)
        let request = try #require(URL(string: ReaderScheme.fileURL + image.path(percentEncoded: true) + "?raw=true"))
        let resource = try ReaderSchemeHandler.contents(
            of: request, documentURL: folder.appending(path: "Notes.md"), grants: grants)
        #expect(resource.data == (try Data(contentsOf: image)))
        #expect(resource.mimeType == "image/svg+xml")
        #expect(resource.textEncoding == nil, "WebKit finds a file's encoding itself")
    }

    /// WebKit stops a request when the page goes elsewhere, and ends the app if that request is then told of a
    /// failure, which can be on its way already.
    @Test(arguments: [false, true])
    func tellsAStoppedRequestOfNoFailure(_ isStopped: Bool) async {
        let (results, continuation) = AsyncThrowingStream<URLSchemeTaskResult, any Error>.makeStream()
        continuation.finish(throwing: CocoaError(.fileReadNoPermission))
        let request = Task { @MainActor in
            while isStopped, !Task.isCancelled { await Task.yield() }
            do {
                for try await _ in ReaderSchemeHandler.Replies(results: results, gate: Gate()) {}
                return "ended"
            } catch {
                return "failed"
            }
        }
        if isStopped { request.cancel() }
        #expect(await request.value == (isStopped ? "ended" : "failed"))
    }

    @Test func servesTheSourceOfADocumentThatHasOne() throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["Notes.md", "Page.html", "Notes.txt"] {
            let file = folder.appending(path: name)
            try Data("<b>Lychee</b>".utf8).write(to: file)
            let source = try ReaderSchemeHandler.contents(
                of: ReaderScheme.pageURL(for: file, showingSource: true), documentURL: file, grants: grants)
            let page = String(decoding: source.data, as: UTF8.self)
            #expect(ReaderScheme.isPage(ReaderScheme.pageURL(for: file, showingSource: true), of: file))
            #expect(page.contains("&lt;b&gt;Lychee&lt;/b&gt;"), "\(name): the text as written")
            #expect(source.textEncoding == "utf-8")
        }
    }

    @Test func leavesADeclaredCharsetToThePage() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).html")
        let html = #"<meta charset="windows-1252"><p>Café</p>"#
        try #require(html.data(using: .windowsCP1252)).write(to: file)
        let source = try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: file, showingSource: true), documentURL: file, grants: grants)
        let page = String(decoding: source.data, as: UTF8.self)
        #expect(page.contains(#"data-encoding="windows-1252""#))
        #expect(page.contains(try #require(html.data(using: .windowsCP1252)).base64EncodedString()))
        #expect(page.contains(ReaderScheme.appURL("source.js").absoluteString))
    }

    @Test func escapesEverythingHTMLWouldReadAsMarkup() {
        #expect(TextPage.escaped(#"<a href="x">&amp;</a>"#) == "&lt;a href=&quot;x&quot;&gt;&amp;amp;&lt;/a&gt;")
        #expect(TextPage.escaped("plain\ttext 筆記\n") == "plain\ttext 筆記\n")
    }
}
