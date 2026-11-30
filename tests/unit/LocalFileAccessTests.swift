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
