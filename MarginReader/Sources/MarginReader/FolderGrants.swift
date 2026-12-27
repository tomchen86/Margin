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

    /// Whether a granted folder holds `file`, directly or in a subfolder, by the place a symbolic link
    /// leads to (``canonicalComponents(_:)``).
    public func covers(_ file: URL) -> Bool {
        folders.withLock { $0.contains { Self.folder($0, holds: file) } }
    }

    /// Whether a granted folder, where it really is, holds `place` (LOCALFILES-5.1).
    func reallyHold(_ place: RealPlace) -> Bool {
        folders.withLock { $0.contains { place.isIn($0) } }
    }

    /// Whether `file` is `folder` itself or lies anywhere below it.
    static func folder(_ folder: URL, holds file: URL) -> Bool {
        guard let folder = canonicalComponents(folder), let file = canonicalComponents(file) else { return false }
        return file.starts(with: folder)
    }

    /// Where `folder` really is (``RealPlace``), or its ``canonicalComponents(_:)`` if the system
    /// can't resolve it, so that two spellings of one folder are one grant.
    static func place(of folder: URL) -> [String] {
        RealPlace(folder)?.components ?? canonicalComponents(folder) ?? folder.pathComponents
    }

    /// The path's components, with `.`, `..`, symbolic links, and a leading `/private` resolved,
    /// so two spellings of one place compare equal.
    ///
    /// Each link the app can read, be it the file or a folder on the way, is followed by hand to the path
    /// it holds, since `realpath` and Foundation give up when iOS keeps the app from looking there. A part
    /// of the path the app can't look at counts as it is written (LOCALFILES-2.3). Nil past as many links
    /// as the system follows, as for links in a circle, which lead nowhere.
    ///
    /// This decides which folder to ask for. What a page may read goes by ``RealPlace`` (LOCALFILES-5.1).
    static func canonicalComponents(_ url: URL) -> [String]? {
        /// The parts of `path`, the last one first; "/" stands for the root.
        func parts(_ path: String) -> [String] {
            path.split(separator: "/").reversed().map(String.init) + (path.hasPrefix("/") ? ["/"] : [])
        }
        var ahead = parts(url.path)
        var place: [String] = []
        var links = 0
        var target = [UInt8](repeating: 0, count: Int(MAXPATHLEN))
        while let part = ahead.popLast() {
            switch part {
            case "/": place = []
            case ".": break
            case "..": _ = place.popLast()
            default:
                place.append(part)
                let length = target.withUnsafeMutableBytes {
                    readlink("/" + place.joined(separator: "/"), $0.baseAddress, $0.count)
                }
                guard length > 0 else { continue }
                links += 1
                guard links <= MAXSYMLINKS else { return nil }
                place.removeLast()
                ahead += parts(String(decoding: target[..<length], as: UTF8.self))
            }
        }
        // The system's own links, such as `/var`, which the app may be unable to read.
        if place.first == "private", place.count > 1, ["etc", "tmp", "var"].contains(place[1]) { place.removeFirst() }
        return ["/"] + place
    }
}
