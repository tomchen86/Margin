import Foundation
import Testing

@testable import MarginReader

/// Which folder covers a file, which folder the reader offers, and which read errors mean a file
/// is out of reach.
@Suite struct LocalFileAccessTests {
    @Test func aFolderHoldsItsSubfoldersAndNothingBeside() {
        let notes = URL(filePath: "/a/Notes", directoryHint: .isDirectory)
        #expect(FolderGrants.folder(notes, holds: URL(filePath: "/a/Notes/images/photo.png")))
        #expect(FolderGrants.folder(notes, holds: URL(filePath: "/a/Notes/Days/../Trip.md")))
        #expect(!FolderGrants.folder(notes, holds: URL(filePath: "/a/Notes 2/photo.png")))
        #expect(!FolderGrants.folder(notes, holds: URL(filePath: "/a/Notes/../Shared/photo.png")))
    }

    @Test func offersTheDeepestFolderHoldingTheDocumentAndEveryBlockedFile() {
        let document = URL(filePath: "/a/Trips/Notes/Trip.md")
        #expect(Reader.folder(holding: document, and: [], inLocationOf: document) == nil)
        #expect(
            Reader.folder(
                holding: document, and: [URL(filePath: "/a/Trips/Notes/images/photo.png")], inLocationOf: document
            )?.path == "/a/Trips/Notes")
        #expect(
            Reader.folder(
                holding: document,
                and: [URL(filePath: "/a/Trips/Notes/images/photo.png"), URL(filePath: "/a/Trips/Shared/photo.png")],
                inLocationOf: document
            )?.path == "/a/Trips")
    }

    /// A page in a granted folder of another location links back to a file beside the document.
    @Test func offersNoFolderAboveTheLocation() {
        #expect(
            Reader.folder(
                holding: URL(filePath: "/b/Elsewhere/Page.md"), and: [URL(filePath: "/a/Notes/images/photo.png")],
                inLocationOf: URL(filePath: "/a/Notes/Trip.md")
            )?.path == "/a/Notes/images", "not /, which holds both and which the owner can't choose")
    }

    @Test func readsOnlyFilesReallyInTheDocumentsFolderGrantsOrMarginsOwnFolder() throws {
        let outer = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outer) }
        let notes = outer.appending(path: "Real/Notes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        for (name, text) in [
            "Real/Notes/Trip.md": "# Trip", "Real/Notes/photo.txt": "photo", "Real/secret.txt": "secret",
        ] {
            try Data(text.utf8).write(to: outer.appending(path: name))
        }
        try FileManager.default.createSymbolicLink(at: outer.appending(path: "Link"), withDestinationURL: notes)
        try FileManager.default.createSymbolicLink(
            at: notes.appending(path: "escape.txt"), withDestinationURL: outer.appending(path: "Real/secret.txt"))
        let owners = FileReading.marginsOwnFolder.appending(path: "margin-unit-\(UUID().uuidString).txt")
        try Data("owner".utf8).write(to: owners)
        defer { try? FileManager.default.removeItem(at: owners) }

        // The owner opened Link/Trip.md: its folder really is Real/Notes.
        let document = outer.appending(path: "Link/Trip.md")
        let grants = FolderGrants(defaultsKey: nil)
        func read(_ path: String) throws -> String {
            String(
                decoding: try FileReading.data(of: URL(filePath: path), document: document, grants: grants),
                as: UTF8.self)
        }
        func isMissing(_ path: String) -> Bool {
            do {
                _ = try read(path)
                return false
            } catch {
                return FileReading.isMissing(error) && !FileReading.isOutOfReach(error)
            }
        }
        #expect(try read(document.path) == "# Trip")
        #expect(try read(outer.appending(path: "Link/photo.txt").path) == "photo")
        #expect(try read(notes.appending(path: "photo.txt").path) == "photo")
        #expect(try read(owners.path) == "owner", "Margin's own folder")
        // `..` after a link leaves the folder the link leads to, Real/Notes, for Real.
        #expect(isMissing(outer.appending(path: "Link").path + "/../secret.txt"))
        #expect(isMissing(notes.path + "/../secret.txt"))
        #expect(isMissing(notes.appending(path: "escape.txt").path), "a link out of the folder")
        #expect(isMissing(Bundle.main.bundleURL.appending(path: "Info.plist").path))
        #expect(isMissing(notes.appending(path: "nothing.txt").path))

        try grants.grant(outer.appending(path: "Real", directoryHint: .isDirectory))
        #expect(try read(notes.path + "/../secret.txt") == "secret", "a granted folder")
        #expect(try read(notes.appending(path: "escape.txt").path) == "secret")
    }

    /// A folder on the way to the file is swapped for a link to an outside folder holding a file
    /// of the same name after the check and before the read: the read gets the checked file.
    @Test func readsTheFileItChecked() throws {
        let outer = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outer) }
        let notes = outer.appending(path: "Notes", directoryHint: .isDirectory)
        let images = notes.appending(path: "images", directoryHint: .isDirectory)
        let outside = outer.appending(path: "Outside", directoryHint: .isDirectory)
        for folder in [images, outside] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data("# Trip".utf8).write(to: notes.appending(path: "Trip.md"))
        try Data("checked".utf8).write(to: images.appending(path: "photo.png"))
        try Data("outside".utf8).write(to: outside.appending(path: "photo.png"))

        var swapped = false
        let read: Data
        do {
            read = try FileReading.data(
                of: images.appending(path: "photo.png"), document: notes.appending(path: "Trip.md"),
                grants: FolderGrants(defaultsKey: nil)
            ) {
                try FileManager.default.moveItem(at: images, to: notes.appending(path: "images-old"))
                try FileManager.default.createSymbolicLink(at: images, withDestinationURL: outside)
                swapped = true
            }
        } catch {
            read = Data()
        }
        #expect(swapped, "the swap ran between the check and the read")
        #expect(String(decoding: read, as: UTF8.self) != "outside", "never the outside file")
        #expect(String(decoding: read, as: UTF8.self) == "checked")
        #expect(
            try String(decoding: Data(contentsOf: images.appending(path: "photo.png")), as: UTF8.self) == "outside",
            "the path now leads outside")
    }

    /// Only a regular file is served: a device or a pipe is missing, wherever it is, and a folder
    /// is neither missing nor out of reach.
    @Test func servesOnlyRegularFiles() throws {
        let notes = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: notes) }
        try FileManager.default.createDirectory(
            at: notes.appending(path: "folder"), withIntermediateDirectories: true)
        let document = notes.appending(path: "Page.html")
        try Data("<p>Page</p>".utf8).write(to: document)
        let pipe = notes.appending(path: "pipe")
        #expect(mkfifo(pipe.path, 0o600) == 0)
        func error(reading file: URL) -> (any Error)? {
            do {
                _ = try FileReading.data(of: file, document: document, grants: FolderGrants(defaultsKey: nil))
                return nil
            } catch {
                return error
            }
        }
        for file in [URL(filePath: "/dev/null"), pipe] {
            let error = try #require(error(reading: file), "\(file.path)")
            #expect(FileReading.isMissing(error) && !FileReading.isOutOfReach(error), "\(file.path)")
        }
        let folder = try #require(error(reading: notes.appending(path: "folder")))
        #expect(!FileReading.isMissing(folder) && !FileReading.isOutOfReach(folder))
    }

    @Test func aLocationIsTheTopFolderThePickerShows() {
        let storage = "/private/var/mobile/Containers/Shared/AppGroup/ABC/File Provider Storage"
        let trip = URL(filePath: storage + "/Trips/Notes/Trip.md")
        #expect(FileReading.isInLocation(URL(filePath: storage + "/Trips/Shared/photo.png"), of: trip))
        #expect(FileReading.isInLocation(URL(filePath: storage + "/Other/photo.png"), of: trip))
        #expect(!FileReading.isInLocation(URL(filePath: storage + "/../photo.png"), of: trip))
        #expect(!FileReading.isInLocation(URL(filePath: "/System/Library/CoreServices/SystemVersion.plist"), of: trip))
        #expect(!FileReading.isInLocation(URL(filePath: "/dev/null"), of: trip))

        let iCloud = URL(filePath: "/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Notes/Trip.md")
        #expect(
            FileReading.isInLocation(
                URL(filePath: "/private/var/mobile/Library/Mobile Documents/iCloud~com~example~app/a.png"),
                of: iCloud))
        #expect(!FileReading.isInLocation(URL(filePath: "/private/var/mobile/Library/photo.png"), of: iCloud))

        // Elsewhere, the location is the document's own folder.
        let elsewhere = URL(filePath: "/a/Notes/Trip.md")
        #expect(FileReading.isInLocation(URL(filePath: "/a/Notes/images/photo.png"), of: elsewhere))
        #expect(!FileReading.isInLocation(URL(filePath: "/a/Shared/photo.png"), of: elsewhere))
    }

    /// Another app's folder is where iOS keeps it, on a device or on a simulator, and the nearest place that iOS names
    /// so counts, whatever the owner's own folders are called.
    @Test(arguments: ["/private/var/mobile", "/Users/owner/Devices/ABC/data", "/a/File Provider Storage/Backup"])
    func aLocationIsNoMoreOfAnotherAppThanItsFolder(_ root: String) {
        let apps = root + "/Containers/Data/Application"
        let app = apps + "/E621E1F8-C36C-495A-93FC-0C247A3E6E5F"
        func isInLocation(_ path: String, of document: String) -> Bool {
            FileReading.isInLocation(URL(filePath: path), of: URL(filePath: document))
        }
        for document in [app + "/Documents/Trip.md", app + "/Documents/Trips/Documents/Trip.md"] {
            for path in ["/Documents/photo.png", "/Documents/Trips/Shared/photo.png"] {
                #expect(isInLocation(app + path, of: document), "\(path)")
            }
            // The document lies in the first two.
            for path in [
                "/Documents", "", "/Library/photo.png", "/photo.png", "/Documents 2/photo.png", "/../photo.png",
                "/../0E984725-C51C-4BF4-9960-E1C80E27ABA0/Documents/photo.png", "/Documents/../Library/photo.png",
            ] {
                #expect(!isInLocation(app + path, of: document), "\(path)")
            }
        }
        #expect(
            !isInLocation(app + "/Documents/a.png", of: app + "/Documents/Mobile Documents/Trip.md"),
            "the nearest place")
    }

    /// A folder called Documents anywhere but where iOS keeps an app's is the owner's own.
    @Test(arguments: [
        "/a/Containers/Data/Application/Trips/Documents", "/a/Containers/Data/Application/Documents",
        "/a/Data/Application/E621E1F8-C36C-495A-93FC-0C247A3E6E5F/Documents",
        "/a/Containers/Data/Application/E621E1F8-C36C-495A-93FC-0C247A3E6E5F/Library/Documents",
    ])
    func takesNoFolderLikeAnAppsForOne(_ folder: String) {
        let document = URL(filePath: folder + "/Trip.md")
        #expect(FileReading.isInLocation(URL(filePath: folder + "/photo.png"), of: document))
        #expect(!FileReading.isInLocation(URL(filePath: folder + "/../photo.png"), of: document))
    }

    /// The folder iOS keeps the app from looking at can't be a file if the document lies in it, or its page would have
    /// the app ask for the folder above it, all that the other app keeps.
    @Test func offersNoFolderTheDocumentLiesInAsAFile() throws {
        let app = FileManager.default.temporaryDirectory.appending(
            path: "\(UUID().uuidString)/Containers/Data/Application/\(UUID().uuidString)", directoryHint: .isDirectory)
        let document = app.appending(path: "Documents/Trips/Notes/Page.html")
        try FileManager.default.createDirectory(
            at: document.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: app.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app.path) }
        func isOutOfReach(_ path: String) -> Bool {
            let file = URL(filePath: app.path + path)
            do {
                _ = try FileReading.data(of: file, document: document, grants: FolderGrants(defaultsKey: nil))
                Issue.record("read \(path)")
                return false
            } catch {
                #expect(FileReading.isMissing(error) != FileReading.isOutOfReach(error), "\(path)")
                return FileReading.isOutOfReach(error)
            }
        }
        for path in ["/Documents/Trips/Shared/photo.png", "/Documents/photo.png", "/Documents/Trips/Not"] {
            #expect(isOutOfReach(path), "\(path)")
        }
        for path in [
            "/Documents", "/Documents/", "/Documents/Trips/Notes/../..", "/Documents/Trips", "/Documents/Trips/Notes",
            "/Library/photo.png", "",
        ] {
            #expect(!isOutOfReach(path), "\(path)")
        }
    }

    /// What the app can read of a link counts, whether or not it may look where the link leads.
    @Test func followsEveryLinkOnTheWayAsFarAsTheAppCanSee() throws {
        let outer = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outer) }
        let hidden = outer.appending(path: "Hidden", directoryHint: .isDirectory)
        for folder in ["Notes", "Hidden/album"] {
            try FileManager.default.createDirectory(
                at: outer.appending(path: folder), withIntermediateDirectories: true)
        }
        for (link, target) in [
            ("Notes/photo.png", "../Hidden/photo.png"), ("Notes/album", "../Hidden/album/"),
            ("Notes/absolute.png", hidden.path + "/./photo.png"), ("Notes/twice.png", "album/../photo.png"),
            ("Alias", "Notes"), ("Hidden/unseen.png", "../Notes/photo.png"),
        ] {
            try FileManager.default.createSymbolicLink(
                atPath: outer.appending(path: link).path, withDestinationPath: target)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: hidden.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hidden.path) }

        let top = try #require(FolderGrants.canonicalComponents(outer))
        for (path, place) in [
            ("Notes/photo.png", "Hidden/photo.png"), ("Notes/album/a.png", "Hidden/album/a.png"),
            ("Notes/album/../a.png", "Hidden/a.png"), ("Notes/absolute.png", "Hidden/photo.png"),
            ("Notes/twice.png", "Hidden/photo.png"), ("Alias/nothing.png", "Notes/nothing.png"),
            ("Hidden/unseen.png", "Hidden/unseen.png"),
        ] {
            let found = FolderGrants.canonicalComponents(URL(filePath: outer.path + "/" + path))
            #expect(found == top + place.split(separator: "/").map(String.init), "\(path)")
        }

        let page = outer.appending(path: "Alias/Page.md")
        #expect(FileReading.isInLocation(outer.appending(path: "Notes/a.png"), of: page))
        #expect(!FileReading.isInLocation(outer.appending(path: "Alias/photo.png"), of: page))
        #expect(
            Reader.folder(holding: page, and: [outer.appending(path: "Alias/photo.png")], inLocationOf: page)?
                .lastPathComponent == outer.lastPathComponent)
        // A page's own files are beside its address, also when that is a link.
        let linked = outer.appending(path: "Notes/photo.png")
        #expect(
            Reader.folder(holding: linked, and: [outer.appending(path: "Notes/images/a.png")], inLocationOf: page)?
                .lastPathComponent == "Notes")
        let grants = FolderGrants(defaultsKey: nil)
        try grants.grant(outer.appending(path: "Notes", directoryHint: .isDirectory))
        #expect(grants.covers(outer.appending(path: "Alias/a.png")))
        #expect(!grants.covers(outer.appending(path: "Notes/album/a.png")), "it holds the link, not the file")
    }

    /// A chain of links ends where the system's own does, and a circle ends at all.
    @Test func followsNoMoreLinksThanTheSystem() throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // From the folder's real path, which has no links of its own to count.
        let real = try #require(RealPlace(folder)).url
        try Data("end".utf8).write(to: real.appending(path: "0"))
        var links = (1...33).map { ("\($0)", "\($0 - 1)") }
        links += [("self", "self"), ("a", "b"), ("b", "a"), ("deeper", "deeper/deeper")]
        for (link, target) in links {
            try FileManager.default.createSymbolicLink(
                atPath: real.appending(path: link).path, withDestinationPath: target)
        }
        for link in links.map(\.0) {
            let file = real.appending(path: link)
            let found = FolderGrants.canonicalComponents(file)
            #expect((found != nil) == FileManager.default.isReadableFile(atPath: file.path), "\(link)")
            #expect(found == nil || found?.last == "0", "\(link)")
        }
        let circle = real.appending(path: "a")
        #expect(!FileReading.isInLocation(circle, of: real.appending(path: "Page.md")), "it leads nowhere")
        #expect(!FolderGrants.folder(real, holds: circle) && !FolderGrants.folder(circle, holds: real))
    }

    @Test(arguments: ["var", "tmp", "etc"])
    func aPlaceHasOneSpellingWithOrWithoutPrivate(_ name: String) {
        let place = ["/", name, "margin-nothing", "a.png"]
        #expect(FolderGrants.canonicalComponents(URL(filePath: "/\(name)/margin-nothing/a.png")) == place)
        #expect(FolderGrants.canonicalComponents(URL(filePath: "/private/\(name)/margin-nothing/a.png")) == place)
    }

    @Test func onlyPermissionErrorsMeanOutOfReach() {
        #expect(FileReading.isOutOfReach(CocoaError(.fileReadNoPermission)))
        #expect(FileReading.isOutOfReach(NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))))
        #expect(
            FileReading.isOutOfReach(
                NSError(
                    domain: NSCocoaErrorDomain, code: CocoaError.fileReadUnknown.rawValue,
                    userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))])))
        #expect(!FileReading.isOutOfReach(CocoaError(.fileReadNoSuchFile)))
        #expect(!FileReading.isOutOfReach(URLError(.fileDoesNotExist)))
    }
}
