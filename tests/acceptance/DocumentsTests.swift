import Foundation
import MarginReader
import SwiftUI
import Testing
import UIKit
import WebKit

@testable import Margin

/// docs/specs/documents/spec.md, through the reader: a `Reader` showing a file in a window, or, for what ends as a
/// document closes, the app's own view of the document.
@MainActor
@Suite(.serialized)
struct DocumentsTests {
    @Test("[DOCUMENTS-3.1] tells iOS it views every kind of document, in place")
    func opensInPlace() throws {
        let info = try #require(Bundle.main.infoDictionary)
        #expect(info["LSSupportsOpeningDocumentsInPlace"] as? Bool == true)
        let declared = try #require(info["CFBundleDocumentTypes"] as? [[String: Any]])
        let types = [
            "net.daringfireball.markdown", "public.html", "public.json", "public.yaml", "public.xml",
            "public.plain-text",
        ]
        for type in types {
            let entry = declared.first { ($0["LSItemContentTypes"] as? [String])?.contains(type) == true }
            #expect(entry?["CFBundleTypeRole"] as? String == "Viewer", "\(type) is declared with the Viewer role")
        }
    }

    @Test("[DOCUMENTS-6.3] keeps every space, tab, and blank line, including a blank first line")
    func keepsWhitespace() async throws {
        let text = "\nfirst line after a blank line\na   b\n\n\n    indented by four\n\tafter a tab\nlast line"
        let shown = try await ShownDocument.show(text, named: "Spacing.txt")
        defer { shown.close() }
        #expect(try await shown.visibleText() == text)
    }

    @Test("[DOCUMENTS-6.3] shows markup as typed")
    func showsMarkupAsTyped() async throws {
        let text = "<b>bold</b> &amp; **stars** <i>not italic</i>\n<p>no paragraph</p> <!-- no comment -->"
        let shown = try await ShownDocument.show(text, named: "Markup.txt")
        defer { shown.close() }
        #expect(try await shown.visibleText() == text)
        #expect(try await shown.boldOrItalicText() == [], "nothing is bold or italic")
    }

    @Test(
        "[DOCUMENTS-6.3] shows JSON, YAML, XML, and SVG as typed",
        arguments: [
            "Data.json": "{\n  \"fruit\": \"Nectarine\",\n  \"count\": 3\n}",
            "Config.yaml": "fruit: Orange\nlist:\n  - one\n  - two",
            "Feed.xml":
                "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<feed>\n  <entry id=\"1\">Quince &amp; pear</entry>\n</feed>",
            "Logo.svg":
                "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">\n  <circle cx=\"20\" cy=\"20\" r=\"18\"/>\n</svg>",
        ])
    func showsDataAsTyped(name: String, text: String) async throws {
        let shown = try await ShownDocument.show(text, named: name)
        defer { shown.close() }
        #expect(try await shown.visibleText() == text)
    }

    @Test("[DOCUMENTS-6.3] shows source code as typed")
    func showsSourceCodeAsTyped() async throws {
        let text = "func first<T: Equatable>(_ items: [T]) -> T? {\n    items.first // a && b < c\n}"
        let shown = try await ShownDocument.show(text, named: "Generic.swift")
        defer { shown.close() }
        #expect(try await shown.visibleText() == text)
    }

    @Test("[DOCUMENTS-6.3] uses the system's monospaced font")
    func usesMonospacedFont() async throws {
        let shown = try await ShownDocument.show("iiiiiiiiii\nMMMMMMMMMM", named: "Widths.txt")
        defer { shown.close() }
        let narrow = try #require(try await shown.lineBoxes(of: "iiiiiiiiii").first)
        let wide = try #require(try await shown.lineBoxes(of: "MMMMMMMMMM").first)
        #expect(narrow.width > 0)
        #expect(abs(narrow.width - wide.width) < 0.5, "ten i are as wide as ten M")
        let family = try #require(try await shown.style("font-family", of: "MMMMMMMMMM"))
        #expect(family.hasPrefix("ui-monospace"), "the system's monospaced font comes first: \(family)")
    }

    @Test("[DOCUMENTS-6.3] wraps long lines and long words within the page")
    func wrapsLongLines() async throws {
        let word = String(repeating: "w", count: 200)
        let line = (0..<20).map { "word\($0)" }.joined(separator: " ") + " " + word + " tail"
        let shown = try await ShownDocument.show("short line\n" + line, named: "Long.txt")
        defer { shown.close() }
        #expect(try await shown.visibleText() == "short line\n" + line)
        let boxes = try await shown.lineBoxes(of: word)
        #expect(boxes.count > 1, "the 200-character word wraps")
        let page = try #require(
            try await shown.evaluate("return [innerWidth, document.documentElement.scrollWidth]") as? [Int])
        #expect(page[1] <= page[0], "the page does not scroll sideways")
        for box in try await shown.lineBoxes(of: line) {
            #expect(box.minX >= 0 && box.maxX <= Double(page[0]), "every line fits the page")
        }
    }

    @Test(
        "[DOCUMENTS-7.3] wraps at 80 characters in a centered column on a wide page", arguments: ["txt", "json"])
    func wrapsAtEightyCharacters(fileExtension: String) async throws {
        let line = String(repeating: "x", count: 200)
        let iPad = CGSize(width: 1194, height: 834)
        let shown = try await ShownDocument.show("0123456789\n" + line, named: "Wide." + fileExtension, in: iPad)
        defer { shown.close() }
        let ten = try #require(try await shown.lineBoxes(of: "0123456789").first)
        let first = try #require(try await shown.lineBoxes(of: line).first)
        #expect(abs(first.width / (ten.width / 10) - 80) < 0.5, "the first line holds 80 characters")
        let page = try #require(try await shown.evaluate("return innerWidth") as? Double)
        #expect(abs(page - iPad.width) < 1, "the page is as wide as the window")
        #expect(abs(first.minX - (page - first.maxX)) <= 1, "the column is centered")
    }

    @Test(
        "[DOCUMENTS-7.3] wraps at the right margin of a phone's page, before 80 characters",
        arguments: ["txt", "json"])
    func wrapsAtPhoneMargin(fileExtension: String) async throws {
        let line = String(repeating: "x", count: 200)
        let shown = try await ShownDocument.show("0123456789\n" + line, named: "Narrow." + fileExtension)
        defer { shown.close() }
        let ten = try #require(try await shown.lineBoxes(of: "0123456789").first)
        let character = ten.width / 10
        let boxes = try await shown.lineBoxes(of: line)
        let first = try #require(boxes.first)
        #expect(first.width / character < 80)
        #expect(boxes.count >= 3, "200 characters take three lines or more")
        let page = try #require(try await shown.evaluate("return innerWidth") as? Double)
        #expect(boxes.allSatisfy { $0.minX >= 0 && $0.maxX <= page })
        #expect(first.minX <= 24, "the left margin is at most 24 points")
        #expect(
            page - first.maxX <= 24 + character,
            "the line wraps within one character of a right margin of at most 24 points")
    }

    @Test("[DOCUMENTS-6.3] shows an empty file as an empty page")
    func showsEmptyFile() async throws {
        let shown = try await ShownDocument.show(Data(), named: "Empty.txt")
        defer { shown.close() }
        #expect(shown.reader.page.url != nil, "the reader shows a page for the file")
        #expect(try await shown.visibleText().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    // MARK: Documents that can't be read

    @Test(
        "[DOCUMENTS-12.1] [DOCUMENTS-13.1] says that a document can't be read, and that iOS refuses it",
        arguments: ["Locked.md", "Locked.html", "Locked.txt"])
    func saysWhyADocumentCantBeRead(name: String) async throws {
        let shown = try await ShownDocument.tryToShow(try ShownDocument.lockedFile(named: name))
        defer { shown.close() }
        let message = "Margin can’t open “\(name)”."
        let lines = await shown.lines(once: message)
        #expect(lines.first == message, "the page says so first, and isn't blank: \(lines)")
        #expect(lines.dropFirst().first == ShownDocument.noPermission, "then why: \(lines)")
        #expect(shown.reader.shownName == "Locked", "under the document's title")
        #expect(shown.reader.shownFile == nil, "with no file to share")
        #expect(shown.reader.folderToOffer == nil, "and no folder to ask for")
    }

    @Test("[DOCUMENTS-13.1] gives iOS's own reason for any other error")
    func givesTheSystemsReasonForAnyOtherError() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A symbolic link to itself is there, and iOS can't read it, whatever the permissions.
        let loop = folder.appending(path: "Loop.md")
        try FileManager.default.createSymbolicLink(at: loop, withDestinationURL: loop)
        let shown = try await ShownDocument.tryToShow(loop)
        defer { shown.close() }
        let message = "Margin can’t open “Loop.md”."
        let reason = CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: loop.path]).localizedDescription
        let lines = await shown.lines(once: message)
        #expect(Array(lines.prefix(2)) == [message, reason], "the page says so, then why: \(lines)")
    }

    @Test("[DOCUMENTS-16.1] says that a document is gone when it opens, with no reason and no Try Again")
    func saysThatADocumentIsGone() async throws {
        let gone = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/Gone.md")
        let shown = try await ShownDocument.tryToShow(gone)
        defer { shown.close() }
        let message = "Margin can’t find “Gone.md”."
        #expect(await shown.lines(once: message) == [message], "the page says that, and nothing else")
        #expect(shown.reader.shownFile == nil, "with no file to share")
    }

    @Test("[DOCUMENTS-16.1] says that a document is gone when it was deleted while it was open")
    func saysThatAnOpenDocumentIsGone() async throws {
        let shown = try await ShownDocument.show("# Notes\n\nLychee orchard\n", named: "Notes.md")
        defer { shown.close() }
        try FileManager.default.removeItem(at: shown.reader.documentURL)
        try? await shown.reader.showSource(true)
        let message = "Margin can’t find “Notes.md”."
        #expect(await shown.lines(once: message) == [message], "the page says that, and nothing else")
        #expect(shown.reader.shownFile == nil, "with no file to share")
    }

    // MARK: A closed document

    /// Once a page has loaded, WebKit holds it until it has drawn once more, whatever the app has let go of by then, and
    /// a script that never ends never lets it draw. Not a UI test: XCUITest stands still for a minute or two with such a
    /// page.
    @Test("[DOCUMENTS-17.1] ends a page whose script never ends from its load on")
    func endsAPageWhoseScriptNeverEnds() async throws {
        let server = try await LoopbackServer.start()
        defer { server.stop() }
        let (window, note) = try await openPageThatNeverEnds(telling: server)
        close(window)
        let heard = try await heard(by: server, changing: note)
        #expect(heard == [], "the closed page's script runs no more, and never reads what note.txt says now")
    }

    /// What holds a closed page can change with iOS, so here the test does.
    @Test("[DOCUMENTS-17.1] reads nothing more for a closed page, whatever still holds it")
    func readsNothingForAClosedPageThatIsHeld() async throws {
        let server = try await LoopbackServer.start()
        defer { server.stop() }
        let (window, note) = try await openPageThatNeverEnds(telling: server)
        let held = try #require(window.rootViewController.flatMap { webView(in: $0.view) }, "the document shows a page")
        close(window)
        let heard = try await heard(by: server, changing: note)
        #expect(!heard.contains("/after"), "the closed page never reads what note.txt says now: \(heard)")
        withExtendedLifetime(held) {}
    }

    /// WebKit hands the question on to iOS and holds the page until iOS answers. Margin has no text for the question, so
    /// iOS never does, and shows nothing.
    @Test(
        "[DOCUMENTS-17.1] ends a page that asks where the owner is, or that holds a frame which does",
        arguments: ["Page.html", "Notes.md"])
    func endsAPageThatAsksWhereTheOwnerIs(name: String) async throws {
        let isFrame = name == "Notes.md"
        let asking = "<script>navigator.geolocation.getCurrentPosition(() => {}, () => {});"
        // Nothing but a frame from https: runs a script of its own on a Markdown page.
        let server = try await LoopbackServer.start(
            secure: isFrame, page: "<!doctype html>\(asking) setInterval(() => fetch('/on'), 250)</script>")
        defer { server.stop() }
        let address = "\(isFrame ? "https" : "http")://127.0.0.1:\(server.port)"
        let page =
            isFrame
            ? "# Notes\n\nLychee orchard\n\n<iframe src=\"\(address)/frame\" allow=\"geolocation\"></iframe>\n"
            : "<!doctype html><p>Kumquat orchard</p>\(asking) setInterval(() => fetch('\(address)/on'), 250)</script>"
        let window = try open(try write([name: page]).appending(path: name))
        let trusting = isFrame ? try await reloadFrame(in: window) : nil
        try await hear("/on", by: server)
        close(window)
        let heard = try await heard(by: server)
        #expect(heard == [], "the closed page's script runs no more, nor does its frame's")
        withExtendedLifetime(trusting) {}
    }

    /// Loads the frame of the Markdown page in `window` once more, now that the page's web view trusts its server.
    private func reloadFrame(in window: UIWindow) async throws -> TrustingDelegate {
        let find = "return document.querySelector('iframe') !== null"
        for _ in 0..<150 {
            if let webView = window.rootViewController.flatMap({ webView(in: $0.view) }), !webView.isLoading,
                try await webView.callAsyncJavaScript(find, contentWorld: .defaultClient) as? Bool == true
            {
                let trusting = TrustingDelegate(standingInFor: webView)
                let again = "const frame = document.querySelector('iframe'); frame.src = frame.src"
                _ = try await webView.callAsyncJavaScript(again, contentWorld: .defaultClient)
                return trusting
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "the page shows no frame"])
    }

    /// Opens, in a window of its own, a page whose script never ends once the page has loaded: four times a second it
    /// reads `note.txt` beside the page and tells `server` what that says, or `nothing` if it can't read it. Returns the
    /// window and `note.txt` once the server has heard `before`.
    private func openPageThatNeverEnds(telling server: LoopbackServer) async throws -> (UIWindow, note: URL) {
        let page = """
            <!doctype html><title>Kumquats</title><p>Kumquat orchard</p>
            <script>
            const start = new MessageChannel();
            start.port1.onmessage = () => {
              for (let times = 1; ; times += 1) {
                let note = "nothing";
                try {
                  const request = new XMLHttpRequest();
                  request.open("GET", "note.txt?" + times, false);
                  request.send();
                  note = request.responseText;
                } catch {}
                navigator.sendBeacon(`http://127.0.0.1:\(server.port)/${note}`);
                const next = performance.now() + 250;
                while (performance.now() < next);
              }
            };
            // A message comes before the page draws again; a timer can come after that.
            addEventListener("load", () => start.port2.postMessage(""));
            </script>
            """
        let folder = try write(["Page.html": page, "note.txt": "before"])
        let window = try open(folder.appending(path: "Page.html"))
        try await hear("/before", by: server)
        return (window, folder.appending(path: "note.txt"))
    }

    /// Writes `files`, texts by name, to a new folder, and returns the folder.
    private func write(_ files: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in files { try Data(text.utf8).write(to: folder.appending(path: name)) }
        return folder
    }

    /// Shows the document `file` in a window of its own, as the app does.
    private func open(_ file: URL) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: DocumentView(fileURL: file))
        window.makeKeyAndVisible()
        return window
    }

    /// Waits until a page has told `server` `path`, and a second more.
    private func hear(_ path: String, by server: LoopbackServer) async throws {
        for _ in 0..<150 where !paths(heardBy: server).contains(path) {
            try await Task.sleep(for: .milliseconds(100))
        }
        try #require(paths(heardBy: server).contains(path), "the page's script runs and tells the server \(path)")
        try await Task.sleep(for: .seconds(1))
    }

    /// Takes the document off the screen for good, as its closing does.
    private func close(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
    }

    /// What a page closed just now tells `server` from 2 s on, for 4 s, with `note`, if any, reading `after` by then.
    private func heard(by server: LoopbackServer, changing note: URL? = nil) async throws -> [String] {
        try await Task.sleep(for: .seconds(2))
        if let note { try Data("after".utf8).write(to: note) }
        let before = server.received.count
        try await Task.sleep(for: .seconds(4))
        return Array(paths(heardBy: server).dropFirst(before))
    }

    /// The paths `server` was asked for, in order, such as `/before`.
    private func paths(heardBy server: LoopbackServer) -> [String] {
        server.received.map { request in
            let words = request.split(separator: " ", maxSplits: 2)
            return words.count > 1 ? String(words[1]) : ""
        }
    }

    private func webView(in view: UIView) -> WKWebView? {
        (view as? WKWebView) ?? view.subviews.lazy.compactMap(webView).first
    }
}
