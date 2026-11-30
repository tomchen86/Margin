import Foundation
import MarginReader
import Testing

/// docs/specs/local-files/spec.md, the grants Margin keeps across launches. Each test keeps its grants
/// under a defaults key of its own, and a new `FolderGrants` with that key stands for Margin opened
/// again.
@Suite(.serialized)
struct FolderGrantsTests {
    @Test("[LOCALFILES-6.1] keeps a grant after its folder is renamed, then replaced by a copy of itself")
    func keepsAGrantAcrossARenameAndAReplace() throws {
        let (key, root) = Self.newPlace()
        defer { Self.remove(key, root) }
        let notes = try Self.folder("Notes", in: root)
        try FolderGrants(defaultsKey: key).grant(notes)

        let renamed = root.appending(path: "Notes 2", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: notes, to: renamed)
        // Opened again: the saved bookmark finds the folder, and says it is stale.
        #expect(
            FolderGrants(defaultsKey: key).covers(renamed.appending(path: "Trip.md")), "the grant follows the rename")
        #expect(Self.saved(key) == 1, "the fresh bookmark takes the stale one's place")
        // Opened once more, before anything else changes: still one bookmark.
        #expect(FolderGrants(defaultsKey: key).covers(renamed.appending(path: "Trip.md")), "the grant stays")
        #expect(Self.saved(key) == 1, "no bookmark is added on a later launch")

        // A sync service can replace a folder by a copy of itself: the same place, another folder.
        let copy = root.appending(path: "Copy", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: renamed, to: copy)
        try FileManager.default.removeItem(at: renamed)
        try FileManager.default.moveItem(at: copy, to: renamed)
        #expect(
            FolderGrants(defaultsKey: key).covers(renamed.appending(path: "Trip.md")),
            "the grant still covers Notes 2, since the stale bookmark was replaced by one for Notes 2")
        #expect(Self.saved(key) == 1, "and there is still one bookmark")
    }

    @Test("[LOCALFILES-7.1] saves one bookmark for a folder granted again, by another path, or after a relaunch")
    func savesOneBookmarkPerFolder() throws {
        let (key, root) = Self.newPlace()
        defer { Self.remove(key, root) }
        let notes = try Self.folder("Notes", in: root)
        let alias = root.appending(path: "Alias", directoryHint: .isDirectory)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: notes)

        let grants = FolderGrants(defaultsKey: key)
        try grants.grant(notes)
        try grants.grant(notes)
        try grants.grant(notes.appending(path: "../Notes", directoryHint: .isDirectory))
        try grants.grant(alias)
        try FolderGrants(defaultsKey: key).grant(notes)

        #expect(Self.saved(key) == 1, "one bookmark for Notes")
        #expect(FolderGrants(defaultsKey: key).covers(notes.appending(path: "Trip.md")), "Notes is still granted")
    }

    // MARK: Fixtures

    /// A defaults key and a folder, both new.
    private static func newPlace() -> (key: String, root: URL) {
        let id = UUID().uuidString
        return (
            "FolderGrantsTests.\(id)",
            FileManager.default.temporaryDirectory.appending(path: id, directoryHint: .isDirectory)
        )
    }

    private static func folder(_ name: String, in root: URL) throws -> URL {
        let folder = root.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("# Trip\n".utf8).write(to: folder.appending(path: "Trip.md"))
        return folder
    }

    /// How many bookmarks are saved under `key`.
    private static func saved(_ key: String) -> Int {
        (UserDefaults.standard.array(forKey: key) ?? []).count
    }

    private static func remove(_ key: String, _ root: URL) {
        UserDefaults.standard.removeObject(forKey: key)
        try? FileManager.default.removeItem(at: root)
    }
}
