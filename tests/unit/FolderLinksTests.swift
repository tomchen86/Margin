import Foundation
import Testing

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
        try Data("<p>Kiwi grove</p><a href=\"../Days\">days</a>".utf8).write(to: document)
        try FileManager.default.createSymbolicLink(
            atPath: outer.path + "/Trips/Notes/Album", withDestinationPath: "../Days")
    }

    @Test(arguments: [
        ("Notes/Photos", true), ("Notes/Photos/", true), ("Notes/", true), ("Notes/.", true), ("Days", true),
        ("Notes/../Days/", true), ("Notes/Trip 1.5", true), ("Notes/Album", true), ("Notes/Page.html", false),
        ("Notes/missing", false), ("Notes/missing/", false), ("Notes/Page.html/", false),
        ("Notes/Report.pages", false), ("Notes/Report.pages/", false),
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

    // MARK: Helpers

    /// As a page's address gives `path`, with its final `/`.
    private func leadsToAFolder(_ path: String) -> Bool {
        FileReading.isFolder(URL(filePath: path), document: document, grants: grants)
    }

    private func setPermissions(_ permissions: Int, of folder: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: folder.path)
    }
}
