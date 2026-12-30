import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What the reader does with files out of reach, and once a folder that holds them is granted. A file
/// with no permissions beside the document stands for one iOS keeps out of reach.
@MainActor
@Suite struct FolderAccessTests {
    let notes: URL
    let grants = FolderGrants(defaultsKey: nil)

    init() throws {
        notes = FileManager.default.temporaryDirectory.appending(
            path: "\(UUID().uuidString)/Notes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        for (name, text) in [
            "Page.html": #"<p>Kiwi grove</p><img src="photo.svg"><a href="Day%201.md">one</a><a href="Other.md">o</a>"#,
            "photo.svg": #"<svg xmlns="http://www.w3.org/2000/svg" width="80" height="40"/>"#,
            "Day 1.md": "# Day 1\n\n## Later\n", "Other.md": "# Other\n\n[back](Page.html)\n",
        ] {
            try Data(text.utf8).write(to: notes.appending(path: name))
        }
    }

    @Test func aScriptsClickCountsForThePagesButtonAndOpensNothingLater() async throws {
        try setPermissions(0, of: "Day 1.md")
        let reader = try await reader()
        var asked: [URL] = []
        reader.askForFolder = { asked.append($0.file) }
        try await click("Day%201.md", in: reader)
        try await wait("the link's file is out of reach") { !reader.filesOutOfReach.isEmpty }
        #expect(reader.filesOutOfReach.map(\.lastPathComponent) == ["Day 1.md"])
        #expect(reader.folderToOffer?.lastPathComponent == "Notes")
        #expect(asked.isEmpty, "only the owner's tap asks at once")

        try setPermissions(0o644, of: "Day 1.md")
        try grants.grant(notes)
        try await reader.reload()
        #expect(reader.shownName == "Page" && !reader.canGoBack, "the page stays")
        #expect(reader.folderToOffer == nil)
    }

    @Test func opensATappedLinkOnlyOnceAGrantedFolderHoldsItsFile() async throws {
        let reader = try await reader()
        let day = notes.appending(path: "Day 1.md")
        let heading = try #require(URL(string: ReaderScheme.pageURL(for: day).absoluteString + "#later"))
        let link = Reader.LinkOutOfReach(file: day, folder: notes, page: heading)
        try await reader.reload(for: link)
        #expect(reader.shownName == "Page" && !reader.canGoBack, "no folder is granted")
        try grants.grant(notes)
        try await reader.reload(for: link)
        #expect(reader.shownName == "Day 1" && reader.canGoBack)
        #expect(reader.page.url?.fragment() == "later", "at the heading the link names")
    }

    @Test(arguments: ["locked", "deleted", "edited"])
    func aReloadedPageOffersOnlyWhatItStillNeeds(_ change: String) async throws {
        try setPermissions(0, of: "photo.svg")
        let reader = try await reader()
        try await wait("the image is out of reach") { !reader.filesOutOfReach.isEmpty }
        let page = notes.appending(path: "Page.html")
        switch change {
        case "locked": try setPermissions(0, of: "Page.html")
        case "deleted": try FileManager.default.removeItem(at: page)
        default: try Data("<p>Papaya</p>".utf8).write(to: page)
        }
        let other = notes.deletingLastPathComponent().appending(path: "Other", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try grants.grant(other)
        try await reader.reload()
        #expect((reader.shownFile == nil) == (change != "edited"), "a message, unless the page still opens")
        #expect(reader.filesOutOfReach.isEmpty && reader.folderToOffer == nil)
    }

    @Test func aPageBroughtBackAndLoadedAgainOffersOnlyWhatItStillNeeds() async throws {
        let maps = notes.appending(path: "Maps", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: maps, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: notes.appending(path: "photo.svg"), to: maps.appending(path: "map.svg"))
        let page = notes.appending(path: "Page.html")
        try Data(#"<img src="photo.svg"><img src="Maps/map.svg"><a href="Other.md">o</a>"#.utf8).write(to: page)
        for name in ["photo.svg", "Maps/map.svg"] { try setPermissions(0, of: name) }
        let reader = try await reader()
        try await wait("both images are out of reach") { reader.filesOutOfReach.count == 2 }
        try await click("Other.md", in: reader)
        try await wait("the link opens") { reader.shownName == "Other" }

        try Data(#"<img src="Maps/map.svg">"#.utf8).write(to: page)
        try setPermissions(0o644, of: "Maps/map.svg")
        try grants.grant(maps)
        reader.goBack()
        try await wait("the page is back, with the map") {
            guard reader.shownName == "Page" else { return false }
            let widths =
                try? await reader.page.callJavaScript("return [...document.images].map((image) => image.naturalWidth)")
                as? [Int]
            return widths == [80]
        }
        #expect(reader.filesOutOfReach.isEmpty, "it no longer shows the photo")
    }

    /// The app can follow a link only once a folder is granted, from another page, and it leads outside.
    @Test func aPageBroughtBackForgetsALinkThatLeadsOutsideAndLoadsOnce() async throws {
        let outside = notes.deletingLastPathComponent().appending(path: "Outside", directoryHint: .isDirectory)
        let hidden = notes.appending(path: "private", directoryHint: .isDirectory)
        for folder in [outside, hidden] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try FileManager.default.moveItem(
            at: notes.appending(path: "photo.svg"), to: outside.appending(path: "photo.svg"))
        try FileManager.default.createSymbolicLink(
            atPath: hidden.appending(path: "photo.svg").path, withDestinationPath: "../../Outside/photo.svg")
        try Data(#"<img src="private/photo.svg"><a href="Other.md">o</a>"#.utf8).write(
            to: notes.appending(path: "Page.html"))
        try setPermissions(0, of: "private")
        defer { try? setPermissions(0o755, of: "private") }
        let reader = try await reader()
        try await wait("the image is out of reach") { !reader.filesOutOfReach.isEmpty }
        #expect(reader.folderToOffer?.lastPathComponent == "Notes", "for the link's own place")
        try await click("Other.md", in: reader)
        try await wait("the link opens") { reader.shownName == "Other" }

        try setPermissions(0o755, of: "private")
        try grants.grant(notes)
        reader.goBack()
        try await wait("the page is back") { reader.shownName == "Page" }
        try await Task.sleep(for: .seconds(1))
        _ = try await reader.page.callJavaScript("window.isTheSamePage = true")
        try await Task.sleep(for: .seconds(1))
        #expect(try await reader.page.callJavaScript("return window.isTheSamePage === true") as? Bool == true)
        #expect(try await reader.page.callJavaScript("return document.images[0].naturalWidth") as? Int == 0)
        #expect(reader.filesOutOfReach.isEmpty && reader.folderToOffer == nil)
    }

    /// The same in another app's folder, where the link leads to that folder itself, which the document lies in. To
    /// offer the one above it would be to offer all that the other app keeps.
    @Test func aPageBroughtBackOffersNoFolderForALinkToItsAppsOwn() async throws {
        let app = "Containers/Data/Application/\(UUID().uuidString)"
        for (name, text) in [
            "Notes/Page.html": #"<img src="../Shared/photo.svg"><a href="../Days/Day.md">one</a>"#,
            "Days/Day.md": "# Day\n", "Shared/beside.txt": "Kiwi grove",
        ] {
            let file = notes.appending(path: "\(app)/Documents/Trips/\(name)")
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        let trips = notes.appending(path: "\(app)/Documents/Trips", directoryHint: .isDirectory)
        try FileManager.default.createSymbolicLink(
            atPath: trips.appending(path: "Shared/photo.svg").path, withDestinationPath: "../..")
        func setReach(_ permissions: Int) throws {
            for name in ["Shared", "Days"] { try setPermissions(permissions, of: "\(app)/Documents/Trips/\(name)") }
        }
        try setReach(0)
        defer { try? setReach(0o755) }
        let reader = Reader(documentURL: trips.appending(path: "Notes/Page.html"), grants: grants)
        try await reader.load()
        try await wait("the image is out of reach") { !reader.filesOutOfReach.isEmpty }
        #expect(reader.folderToOffer?.lastPathComponent == "Trips", "for the link's own place")

        // As once the owner has tapped the page's link and chosen its folder.
        try setReach(0o755)
        try grants.grant(trips)
        try await click("../Days/Day.md", in: reader)
        try await wait("the link opens") { reader.shownName == "Day" }
        reader.goBack()
        try await wait("the page is back") { reader.shownName == "Page" && !reader.page.isLoading }
        #expect(reader.filesOutOfReach.isEmpty && reader.folderToOffer == nil)
    }

    @Test func aPageOpenedAnewOffersOnlyWhatItStillNeeds() async throws {
        try setPermissions(0, of: "photo.svg")
        let reader = try await reader()
        try await wait("the image is out of reach") { !reader.filesOutOfReach.isEmpty }
        try await click("Other.md", in: reader)
        try await wait("the link opens") { reader.shownName == "Other" }
        try Data("<p>Papaya</p>".utf8).write(to: notes.appending(path: "Page.html"))
        try await click("Page.html", in: reader)
        try await wait("the link back opens") { reader.shownName == "Page" }
        #expect(reader.filesOutOfReach.isEmpty && reader.folderToOffer == nil)
    }

    @Test func namesTheFolderOfThePageALinkLedTo() async throws {
        let chapters = notes.appending(path: "Sub", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: chapters, withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: notes.appending(path: "photo.svg"), to: chapters.appending(path: "photo.svg"))
        try Data(#"<img src="photo.svg">"#.utf8).write(to: chapters.appending(path: "Chapter.html"))
        try Data(#"<a href="Sub/Chapter.html">one</a>"#.utf8).write(to: notes.appending(path: "Page.html"))
        try setPermissions(0, of: "Sub/photo.svg")
        let reader = try await reader()
        try await click("Sub/Chapter.html", in: reader)
        try await wait("the chapter's image is out of reach") { !reader.filesOutOfReach.isEmpty }
        #expect(reader.shownName == "Chapter" && reader.folderToOffer?.lastPathComponent == "Sub")
    }

    /// A script's click on a link in a frame that leaves the whole page counts for the page.
    @Test func aLinkInAFrameCountsForThePageTheFrameIsIn() async throws {
        try Data(
            """
            <a target="_top" href="Page.html#end">end</a><a target="_top" href="Day%201.md">one</a>
            <script>onmessage = (message) => document.links[message.data].click()</script>
            """.utf8
        ).write(to: notes.appending(path: "Frame.html"))
        try Data(#"<img src="photo.svg"><p id="end">End</p><iframe src="Frame.html"></iframe>"#.utf8).write(
            to: notes.appending(path: "Page.html"))
        for name in ["photo.svg", "Day 1.md"] { try setPermissions(0, of: name) }
        let reader = try await reader()
        try await wait("the image is out of reach") { reader.filesOutOfReach.count == 1 }
        func clickInFrame(_ link: Int) async throws {
            _ = try await reader.page.callJavaScript(
                "frames[0].postMessage(link, '*'); return true", arguments: ["link": link])
        }
        try await clickInFrame(0)
        try await wait("the page goes to its heading") { reader.page.url?.fragment() == "end" }
        #expect(reader.filesOutOfReach.map(\.lastPathComponent) == ["photo.svg"], "the page is still the same")
        try await clickInFrame(1)
        try await wait("the link's file is out of reach too") { reader.filesOutOfReach.count == 2 }
        #expect(reader.shownName == "Page" && reader.folderToOffer?.lastPathComponent == "Notes")
    }

    @Test func aPageBroughtBackShowsTheFilesAFolderGrantedSinceHolds() async throws {
        try setPermissions(0, of: "photo.svg")
        let reader = try await reader()
        try await wait("the image is out of reach") { !reader.filesOutOfReach.isEmpty }
        try await click("Other.md", in: reader)
        try await wait("the link opens") { reader.shownName == "Other" }
        #expect(reader.filesOutOfReach.isEmpty, "they are the other page's")

        try setPermissions(0o644, of: "photo.svg")
        try grants.grant(notes)
        try await reader.reload()  // It forgets this page's files, not those of the page before.
        reader.goBack()
        try await wait("the page is back, with its image") {
            guard reader.shownName == "Page" else { return false }
            let width = try? await reader.page.callJavaScript("return document.images[0].naturalWidth") as? Int
            return width == 80
        }
        #expect(reader.folderToOffer == nil && !reader.canGoBack)
    }

    // MARK: Helpers

    private func reader() async throws -> Reader {
        let reader = Reader(documentURL: notes.appending(path: "Page.html"), grants: grants)
        try await reader.load()
        return reader
    }

    /// Clicks the page's link to `address`, as a script of the page would.
    private func click(_ address: String, in reader: Reader) async throws {
        _ = try await reader.page.callJavaScript(
            "document.querySelector(`a[href=\"${address}\"]`).click(); return true", arguments: ["address": address])
    }

    /// Waits up to 10 s for `condition`.
    private func wait(_ what: Comment, for condition: () async -> Bool) async throws {
        for _ in 0..<100 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        Issue.record(what)
    }

    private func setPermissions(_ permissions: Int, of name: String) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: permissions], ofItemAtPath: notes.appending(path: name).path)
    }
}
