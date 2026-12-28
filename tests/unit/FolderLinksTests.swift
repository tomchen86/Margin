import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What counts as a folder behind a link, and what the reader says of one. A folder with no permissions stands
/// for one iOS keeps the app from looking into.
@MainActor
@Suite struct FolderLinksTests {
    let outer = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString, directoryHint: .isDirectory)
    let document: URL
    let grants = FolderGrants(defaultsKey: nil)

    init() throws {
        document = outer.appending(path: "Trips/Notes/Page.html")
        for path in ["Trips/Notes/Photos", "Trips/Days", "Trips/Notes/Report.pages", "Trips/Notes/Trip 1.5"] {
            try FileManager.default.createDirectory(
                at: outer.appending(path: path), withIntermediateDirectories: true)
        }
        for name in ["Page.html", "Second.html", "Third.html"] {
            try Data("<p>Kiwi grove</p>".utf8).write(to: document.deletingLastPathComponent().appending(path: name))
        }
        for (link, place) in [("Album", "../Days"), ("Link.pages", "Report.pages"), ("Report", "Report.pages")] {
            try FileManager.default.createSymbolicLink(
                atPath: outer.path + "/Trips/Notes/" + link, withDestinationPath: place)
        }
    }

    @Test(arguments: [
        ("Notes/Photos", true), ("Notes/Photos/", true), ("Notes/", true), ("Notes/.", true), ("Days", true),
        ("Notes/../Days/", true), ("Notes/Trip 1.5", true), ("Notes/Album", true), ("Notes/Page.html", false),
        ("Notes/missing", false), ("Notes/missing/", false), ("Notes/Page.html/", false),
        ("Notes/Report.pages", false), ("Notes/Report.pages/", false), ("Notes/Link.pages", false),
        ("Notes/Report", false),
    ])
    func goesByWhatTheAppSees(_ path: String, _ isFolder: Bool) {
        #expect(leadsToAFolder(outer.path + "/Trips/" + path) == isFolder)
    }

    /// Where the app can't look, the address tells, and a folder the document lies in can't be a file.
    @Test func goesByTheAddressWhereTheAppCantLook() throws {
        try setPermissions(0, of: outer)
        defer { try? setPermissions(0o755, of: outer) }
        for path in ["/Trips/Days/", "/Trips/missing/", "/Trips/Notes", "/Trips", "/Trips/Notes/../../Trips"] {
            #expect(leadsToAFolder(outer.path + path), "\(path)")
        }
        for path in ["/Trips/Days", "/Trips/Day 1.md", "/Trips/Not", "/Trips/Notes/Page.html"] {
            #expect(!leadsToAFolder(outer.path + path), "\(path)")
        }
        #expect(leadsToAFolder("/"))
    }

    /// The page that a link leads to says so wherever the folder is. What a page loads is answered as before,
    /// so its scripts don't learn which folders there are.
    @Test(arguments: ["/System/Library/CoreServices", "/System/Library/CoreServices/"])
    func saysItCantShowAFolderElsewhere(_ path: String) throws {
        let url = ReaderScheme.pageURL(for: URL(filePath: path))
        let page = try ReaderSchemeHandler.contents(of: url, documentURL: document, grants: grants, asPage: true)
        #expect(page.isMessage)
        #expect(String(decoding: page.data, as: UTF8.self).contains("Margin can’t show “CoreServices”."))
        #expect {
            try ReaderSchemeHandler.contents(of: url, documentURL: document, grants: grants)
        } throws: { FileReading.isMissing($0) }
    }

    /// A script can give its page a folder's address and load that in a frame, which ``ReaderSchemeHandler`` would
    /// answer as the page. It reads the same there whether the folder exists or not.
    @Test(arguments: [
        "add('iframe', { src: address })", "add('object', { data: address })",
        "add('embed', { src: address, type: 'text/html' })",
        "add('iframe', { srcdoc: `<iframe src='${address}'></iframe>` })",
        "add('iframe', { srcdoc: `<script>location = '${address}'</` + 'script>' })",
        "add('iframe', { name: 'in' }); add('form', { action: address, method: 'post', target: 'in' }).submit()",
    ])
    func aScriptCantTellWhetherAFolderExists(_ way: String) async throws {
        let reader = Reader(documentURL: document, grants: grants)
        try await reader.load()
        var texts: [String] = []
        for name in ["CoreServices", "NoSuchFolder"] {
            let address = "/System/Library/" + name
            let text = try await framed(by: "history.replaceState(null, '', address); " + way, address, in: reader)
            texts.append(text.replacing(name, with: ""))
        }
        #expect(texts[0] == texts[1])
    }

    /// As its author wrote it (HTML-1.2), be it the document or a page a link led to (LINKS-3.1).
    @Test func aPageCanFrameItself() async throws {
        let reader = Reader(documentURL: document, grants: grants)
        try await reader.load()
        #expect(try await framed(by: "add('iframe', { src: address })", "Page.html", in: reader) == "Kiwi grove")
        try await tap("Second.html", in: reader)
        for _ in 0..<50 where reader.shownName != "Second" { try await Task.sleep(for: .milliseconds(100)) }
        #expect(try await framed(by: "add('iframe', { src: address })", "Second.html", in: reader) == "Kiwi grove")
    }

    /// Once a folder is granted, the app sees that the link it asked for leads to a folder.
    @Test(arguments: [true, false])
    func showsAFolderOnceItIsGranted(_ canShow: Bool) async throws {
        let reader = Reader(documentURL: document, grants: grants)
        try await reader.load()
        var folders: [String] = []
        reader.showFolder = {
            folders.append($0.lastPathComponent)
            return canShow
        }
        let days = outer.appending(path: "Trips/Days")
        let trips = outer.appending(path: "Trips", directoryHint: .isDirectory)
        let link = Reader.LinkOutOfReach(file: days, folder: trips, page: ReaderScheme.pageURL(for: days))
        try grants.grant(trips)
        try await reader.reload(for: link)
        for _ in 0..<30 where reader.shownName == "Page" { try await Task.sleep(for: .milliseconds(100)) }
        #expect(folders == ["Days"])
        #expect(reader.shownName == (canShow ? "Page" : "Days") && reader.canGoBack != canShow)
        #expect((reader.shownFile == nil) != canShow, "a message, if the browser can't show it")
    }

    /// iOS can take its time to show a folder. A page the owner has gone to by then stays.
    @Test(arguments: ["stay", "link", "Go Back"], [true, false])
    func leavesThePageTheOwnerWentToMeanwhile(_ owner: String, _ canShow: Bool) async throws {
        let reader = Reader(documentURL: document, grants: grants)
        try await reader.load()
        try await tap("Second.html", in: reader)
        for _ in 0..<50 where reader.shownName != "Second" { try await Task.sleep(for: .milliseconds(100)) }
        var asked = 0
        var isAnswered = false
        var isClosed = false
        reader.showFolder = { _ in
            asked += 1
            try? await Task.sleep(for: .milliseconds(800))
            isAnswered = true
            return canShow
        }
        reader.closeDocument = { isClosed = true }
        try await tap("Photos", in: reader)
        for _ in 0..<50 where asked == 0 { try await Task.sleep(for: .milliseconds(100)) }
        // Only the click counts as a tap, not the app's own load of the folder's page.
        reader.navigation.tappedForNewWindow = nil
        switch owner {
        case "link": try await tap("Third.html", in: reader)
        case "Go Back": reader.goBack()
        default: break
        }
        for _ in 0..<50 where !isAnswered { try await Task.sleep(for: .milliseconds(100)) }
        #expect(asked == 1 && isAnswered, "the tapped link leads to a folder")
        // Time to close the document, or to load another page, for one that shouldn't.
        try await Task.sleep(for: .milliseconds(500))
        let shown = ["stay": canShow ? "Second" : "Photos", "link": "Third", "Go Back": "Page"]
        for _ in 0..<50 where reader.shownName != shown[owner] { try await Task.sleep(for: .milliseconds(100)) }
        #expect(reader.shownName == shown[owner])
        #expect(isClosed == (owner == "stay" && canShow))
    }

    // MARK: Helpers

    /// Has a script click a link to `file`, beside the document, and has the click count as the owner's tap, as the
    /// app's own load of a tapped link that asks for a new window does.
    private func tap(_ file: String, in reader: Reader) async throws {
        let address = ReaderScheme.pageURL(for: document.deletingLastPathComponent().appending(path: file))
        reader.navigation.tappedForNewWindow = address
        _ = try await reader.page.callJavaScript(
            "Object.assign(document.createElement('a'), { href: address }).click(); return true",
            arguments: ["address": address.absoluteString])
    }

    /// What a page's script reads in the frame `script` adds for `address`, and in the frames in that, once they
    /// say something, or after 2 s.
    private func framed(by script: String, _ address: String, in reader: Reader) async throws -> String {
        _ = try await reader.page.callJavaScript(
            """
            window.added = [];
            const add = (tag, attributes) => {
              const element = Object.assign(document.createElement(tag), attributes);
              document.body.append(element);
              added.push(element);
              return element;
            };
            \(script);
            return true;
            """, arguments: ["address": address])
        var text = ""
        for _ in 0..<20 where !text.contains(" ") {
            try await Task.sleep(for: .milliseconds(100))
            let read = try await reader.page.callJavaScript(
                """
                const read = (frame) => {
                  let text = "";
                  try { text = frame.document.body.innerText } catch (error) { text = error.name }
                  for (let index = 0; index < frame.length; index++) text += "|" + read(frame[index]);
                  return text;
                };
                return window[0] ? read(window[0]) : "";
                """)
            text = try #require(read as? String)
        }
        _ = try await reader.page.callJavaScript("for (const element of added) element.remove(); return true")
        return text
    }

    /// As a page's address gives `path`, with its final `/`.
    private func leadsToAFolder(_ path: String) -> Bool {
        FileReading.isFolder(URL(filePath: path), document: document, grants: grants)
    }

    private func setPermissions(_ permissions: Int, of folder: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: folder.path)
    }
}
