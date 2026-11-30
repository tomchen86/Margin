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
        #expect(Reader.folder(holding: document, and: []) == nil)
        #expect(
            Reader.folder(holding: document, and: [URL(filePath: "/a/Trips/Notes/images/photo.png")])?.path
                == "/a/Trips/Notes")
        #expect(
            Reader.folder(
                holding: document,
                and: [URL(filePath: "/a/Trips/Notes/images/photo.png"), URL(filePath: "/a/Trips/Shared/photo.png")]
            )?.path == "/a/Trips")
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
