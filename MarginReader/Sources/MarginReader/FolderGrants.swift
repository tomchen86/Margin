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
    public init(defaultsKey: String?) {
        self.defaultsKey = defaultsKey
        var resolved: [URL] = []
        let bookmarks = defaultsKey.flatMap { UserDefaults.standard.array(forKey: $0) as? [Data] } ?? []
        for bookmark in bookmarks {
            var stale = false
            guard let folder = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale) else { continue }
            _ = folder.startAccessingSecurityScopedResource()
            resolved.append(folder)
        }
        folders = Mutex(resolved)
    }

    /// Keeps access to `folder`, which the owner chose in the folder picker, now and after relaunching.
    public func grant(_ folder: URL) throws {
        _ = folder.startAccessingSecurityScopedResource()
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

    /// The path's components, with `.`, `..`, symbolic links, and a leading `/private` resolved,
    /// so two spellings of one place compare equal.
    static func canonicalComponents(_ url: URL) -> [String] {
        url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
    }
}
