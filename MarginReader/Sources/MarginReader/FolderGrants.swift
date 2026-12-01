import Foundation
import Synchronization

/// The folders the owner granted Margin access to, kept as bookmarks across launches (ADR-0004).
/// A grant covers its folder and every subfolder, for every document, until Margin is deleted.
public final class FolderGrants: Sendable {
    /// The grants every reader uses.
    public static let shared = FolderGrants(defaultsKey: "grantedFolderBookmarks")
    /// No folders, and none kept: the grants of a reader that loads only its document.
    static let none = FolderGrants(defaultsKey: nil)

    /// Where the bookmarks are kept, or nil to keep none.
    private let defaultsKey: String?
    /// The granted folders, each accessed for as long as the app runs.
    private let folders: Mutex<[URL]>

    /// Grants kept under `defaultsKey` in the app's defaults, read back as they were saved; nil keeps
    /// none. Public so that acceptance tests can stand for a relaunch with a key of their own.
    ///
    /// A bookmark that resolves as stale, as after its folder was moved or renamed, is saved again
    /// fresh in its place, so it still finds the folder once a sync service replaces it by a copy of
    /// itself (LOCALFILES-6.1). A second bookmark for a folder already read back, as a version before
    /// LOCALFILES-7.1 could save, is dropped (LOCALFILES-9.1). One that doesn't resolve is kept as it
    /// is, as its folder may come back.
    public init(defaultsKey: String?) {
        self.defaultsKey = defaultsKey
        var resolved: [URL] = []
        var places: [[String]] = []
        let bookmarks = defaultsKey.flatMap { UserDefaults.standard.array(forKey: $0) as? [Data] } ?? []
        var kept: [Data] = []
        for bookmark in bookmarks {
            var stale = false
            guard let folder = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale) else {
                kept.append(bookmark)
                continue
            }
            _ = folder.startAccessingSecurityScopedResource()
            let place = Self.place(of: folder)
            if places.contains(place) {
                folder.stopAccessingSecurityScopedResource()
                continue
            }
            places.append(place)
            resolved.append(folder)
            kept.append(stale ? (try? folder.bookmarkData()) ?? bookmark : bookmark)
        }
        if let defaultsKey, kept != bookmarks { UserDefaults.standard.set(kept, forKey: defaultsKey) }
        folders = Mutex(resolved)
    }

    /// Keeps access to `folder`, which the owner chose in the folder picker, now and after relaunching.
    /// A folder already granted, where it really is, keeps its one bookmark (LOCALFILES-7.1).
    public func grant(_ folder: URL) throws {
        let scoped = folder.startAccessingSecurityScopedResource()
        let place = Self.place(of: folder)
        if folders.withLock({ $0.contains { Self.place(of: $0) == place } }) {
            if scoped { folder.stopAccessingSecurityScopedResource() }
            return
        }
        if let defaultsKey {
            let bookmark = try folder.bookmarkData()
            let saved = UserDefaults.standard.array(forKey: defaultsKey) as? [Data] ?? []
            UserDefaults.standard.set(saved + [bookmark], forKey: defaultsKey)
        }
        folders.withLock { $0.append(folder) }
    }

    /// Whether a granted folder holds `file`, directly or in a subfolder.
    public func covers(_ file: URL) -> Bool {
        folders.withLock { $0.contains { Self.folder($0, holds: file) } }
    }

    /// Whether a granted folder, where it really is, holds `place` (LOCALFILES-5.1).
    func reallyHold(_ place: RealPlace) -> Bool {
        folders.withLock { $0.contains { place.isIn($0) } }
    }

    /// Whether `file` is `folder` itself or lies anywhere below it.
    static func folder(_ folder: URL, holds file: URL) -> Bool {
        let folder = canonicalComponents(folder)
        return canonicalComponents(file).starts(with: folder)
    }

    /// Where `folder` really is (``RealPlace``), or its ``canonicalComponents(_:)`` if the system
    /// can't resolve it, so that two spellings of one folder are one grant.
    static func place(of folder: URL) -> [String] {
        RealPlace(folder)?.components ?? canonicalComponents(folder)
    }

    /// The path's components, with `.`, `..`, symbolic links, and a leading `/private` resolved,
    /// so two spellings of one place compare equal.
    static func canonicalComponents(_ url: URL) -> [String] {
        url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
    }
}
