import FileProvider
import Foundation

/// The one way the reader reads a file from disk: the document, or a file its page loads.
enum FileReading {
    /// The contents of `file`, read for the page of `document`. Reading the document uses its
    /// security scope; a file in a granted folder is readable through the grant.
    ///
    /// Any other file is served only from where it really is in the document's folder, a granted
    /// folder, or Margin's own folder (LOCALFILES-5.1), and only if it is a regular file
    /// (LOCALFILES-8.1). A folder there throws an error that is neither missing nor out of reach,
    /// so a link to a package, which counts as a file, shows that the reader can't show it.
    ///
    /// A regular file iOS keeps out of reach in the document's location throws iOS's own error, so
    /// its folder is offered (LOCALFILES-2.3). The document, or a file in one of those places, that is
    /// there and can't be read for any other reason throws ``UnreadableFile``. Anything else,
    /// including a file the app can read anywhere else, is answered as missing.
    static func data(of file: URL, document: URL, grants: FolderGrants) throws -> Data {
        try data(of: file, document: document, grants: grants, betweenCheckAndRead: {})
    }

    /// ``data(of:document:grants:)``, calling `betweenCheckAndRead` after the check of where the
    /// file really is and before the read, so a test can change the disk in between.
    ///
    /// The file is opened once, the check is of where the opened file is (`F_GETPATH`), and the
    /// read is from the same descriptor, so a folder on the way swapped for a symbolic link after
    /// the check can't change which file is read.
    static func data(
        of file: URL, document: URL, grants: FolderGrants, betweenCheckAndRead: () throws -> Void
    ) throws -> Data {
        #if DEBUG
            if SandboxSimulation.isOn, !SandboxSimulation.allows(file, document: document, grants: grants) {
                throw refused(file, document: document, grants: grants)
            }
        #endif
        if file.standardizedFileURL == document.standardizedFileURL {
            let scoped = document.startAccessingSecurityScopedResource()
            defer { if scoped { document.stopAccessingSecurityScopedResource() } }
            do {
                return try Data(contentsOf: document)
            } catch let error where !isMissing(error) {
                throw UnreadableFile(document, because: error)
            }
        }
        // Non-blocking, so opening a pipe doesn't wait for a writer.
        let descriptor = open(file.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw notOpened(file, errno, document: document, grants: grants)
        }
        defer { close(descriptor) }
        var info = stat()
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fstat(descriptor, &info) == 0, fcntl(descriptor, F_GETPATH, &path) != -1 else { throw missing(file) }
        let place = RealPlace(resolvedPath: String(cString: path))
        guard mayRead(place, document: document, grants: grants) else { throw missing(file) }
        switch info.st_mode & S_IFMT {
        case S_IFREG: break
        case S_IFDIR: throw POSIXError(.EISDIR, userInfo: [NSURLErrorKey: file, NSFilePathErrorKey: file.path])
        default: throw missing(file)
        }
        try betweenCheckAndRead()
        do {
            return try FileHandle(fileDescriptor: descriptor, closeOnDealloc: false).readToEnd() ?? Data()
        } catch {
            throw UnreadableFile(file, because: self.error(.fileReadUnknown, file, underlying: error))
        }
    }

    /// Whether a page of `document` may read what really is at `place` (LOCALFILES-5.1).
    private static func mayRead(_ place: RealPlace, document: URL, grants: FolderGrants) -> Bool {
        place.isIn(document.deletingLastPathComponent()) || place.isIn(marginsOwnFolder) || grants.reallyHold(place)
    }

    /// The error for a file that `open` fails for with `code`.
    static func notOpened(_ file: URL, _ code: Int32, document: URL, grants: FolderGrants) -> any Error {
        switch code {
        case EPERM, EACCES: return refused(file, document: document, grants: grants)
        case _ where nothingThere.contains(code): return missing(file)
        default:
            // The file is there, as when its download fails (DOCUMENTS-14.1), which the reader says
            // only of a file a page may read.
            guard isRegular(file, document: document, grants: grants), let place = RealPlace(file),
                mayRead(place, document: document, grants: grants)
            else { return missing(file) }
            let error = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
            return UnreadableFile(file, because: self.error(.fileReadUnknown, file, underlying: error))
        }
    }

    /// The error for a file iOS refuses the app. A regular file in a granted folder or in Margin's own
    /// can't be read, as no folder is left to ask for (LINKS-15.1). Another one in the document's
    /// location is out of reach, and gets iOS's own error, as the owner could grant its folder
    /// (LOCALFILES-2.3). Anything else is missing (LOCALFILES-8.1). A symbolic link counts as the place it
    /// leads to, as far as the app can follow it (``FolderGrants/canonicalComponents(_:)``).
    private static func refused(_ file: URL, document: URL, grants: FolderGrants) -> any Error {
        guard isRegular(file, document: document, grants: grants) else { return missing(file) }
        let error = error(.fileReadNoPermission, file)
        if grants.covers(file) || FolderGrants.folder(marginsOwnFolder, holds: file) {
            return UnreadableFile(file, because: error)
        }
        return isInLocation(file, of: document) ? error : missing(file)
    }

    /// The error codes that mean nothing is there, or a symbolic link leads nowhere or in a circle
    /// (LINKS-15.1).
    private static let nothingThere: Set<Int32> = [ENOENT, ENOTDIR, ELOOP, ENAMETOOLONG]

    /// Whether `file` is a regular file, as far as the app can tell: a file iOS keeps out of reach
    /// usually can't be looked at either, and counts as one.
    private static func isRegular(_ file: URL, document: URL, grants: FolderGrants) -> Bool {
        fileType(at: file, document: document, grants: grants).map { $0 == S_IFREG } ?? true
    }

    /// Whether a link to `file` leads to a folder (LINKS-23.1): the app sees one there, other than a
    /// package, which counts as a file; or iOS keeps the app from looking, and the address ends in `/` or
    /// is that of a folder `document` lies in, since a file holds no document.
    static func isFolder(_ file: URL, document: URL, grants: FolderGrants) -> Bool {
        guard let type = fileType(at: file, document: document, grants: grants) else {
            return file.hasDirectoryPath || FolderGrants.folder(file, holds: document.deletingLastPathComponent())
        }
        // iOS calls no symbolic link a package, so it is asked about the place the link leads to.
        let place = RealPlace(file)?.url ?? file
        return type == S_IFDIR && (try? place.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true
    }

    /// The type of what is at `file` (`S_IFMT`), 0 if nothing is, or nil where iOS keeps the app from looking.
    private static func fileType(at file: URL, document: URL, grants: FolderGrants) -> mode_t? {
        #if DEBUG
            if SandboxSimulation.isOn, !SandboxSimulation.allows(file, document: document, grants: grants) {
                return nil
            }
        #endif
        var info = stat()
        if stat(file.path, &info) == 0 { return info.st_mode & S_IFMT }
        return nothingThere.contains(errno) ? 0 : nil
    }

    private static func missing(_ file: URL) -> CocoaError { error(.fileReadNoSuchFile, file) }

    /// iOS's own error for `file`, whose description names it.
    private static func error(_ code: CocoaError.Code, _ file: URL, underlying: (any Error)? = nil) -> CocoaError {
        var userInfo: [String: Any] = [NSURLErrorKey: file, NSFilePathErrorKey: file.path]
        userInfo[NSUnderlyingErrorKey] = underlying
        return CocoaError(code, userInfo: userInfo)
    }

    /// The folders that start a location: a file provider's folder, which holds On My iPhone or a
    /// provider's files, and iCloud Drive's, whose top level the picker shows with the apps'
    /// iCloud folders.
    static let locationFolderNames: Set<String> = ["File Provider Storage", "Mobile Documents"]

    /// Whether `file` is one in the document's location (``location(ofDocumentIn:)``), and none of the folders the
    /// document lies in: those are no files, and the folder that holds the location itself can hold all that another app
    /// keeps (LOCALFILES-15.1).
    static func isInLocation(_ file: URL, of document: URL) -> Bool {
        guard let folder = FolderGrants.canonicalComponents(document.deletingLastPathComponent()),
            let file = FolderGrants.canonicalComponents(file)
        else { return false }
        return file.starts(with: location(ofDocumentIn: folder)) && !folder.starts(with: file)
    }

    /// The location of a document in `folder`, both as the parts of a path: the top folder the system folder picker
    /// shows for the place the document is in (LOCALFILES-2.3). Found from the path: the nearest
    /// folder above the document named in ``locationFolderNames`` or ``isAppsFolder(_:in:)``, or else
    /// the document's own folder. The system's own answer, from the file provider, is left to a device check.
    static func location(ofDocumentIn folder: [String]) -> [String] {
        let top = folder.indices.last { locationFolderNames.contains(folder[$0]) || isAppsFolder($0, in: folder) }
        return top.map { Array(folder[...$0]) } ?? folder
    }

    /// Whether the folder at `index` of a path is an app's own folder, which the picker shows in On My iPhone under
    /// the app's name (LOCALFILES-15.1): `Documents` in what iOS keeps for that app, by an ID, for no other to see.
    private static func isAppsFolder(_ index: Int, in path: [String]) -> Bool {
        index >= 4 && path[index] == "Documents" && UUID(uuidString: path[index - 1]) != nil
            && path[(index - 4)..<(index - 1)] == ["Containers", "Data", "Application"]
    }

    /// Margin's own folder, the app's Documents folder, which Files shows as On My iPhone › Margin.
    static var marginsOwnFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Whether `error` means the file does not exist.
    static func isMissing(_ error: any Error) -> Bool {
        chain(error).contains {
            $0.domain == NSCocoaErrorDomain && $0.code == CocoaError.fileReadNoSuchFile.rawValue
                || $0.domain == NSPOSIXErrorDomain && $0.code == Int(ENOENT)
        }
    }

    /// Whether `error` means iOS keeps the file out of the app's reach, as opposed to the file not
    /// existing or not being readable for another reason.
    static func isOutOfReach(_ error: any Error) -> Bool {
        chain(error).contains {
            $0.domain == NSCocoaErrorDomain && $0.code == CocoaError.fileReadNoPermission.rawValue
                || $0.domain == NSPOSIXErrorDomain && [Int(EPERM), Int(EACCES)].contains($0.code)
        }
    }

    /// Whether `error` means a file's contents couldn't be downloaded (DOCUMENTS-14.1): the network or
    /// the file's provider can't be reached, or the system gave up waiting for the contents, which a
    /// read of such a file reports as a time-out or a deadlock.
    static func isFailedDownload(_ error: any Error) -> Bool {
        chain(error).contains {
            switch $0.domain {
            case NSURLErrorDomain: networkErrors.contains(URLError.Code(rawValue: $0.code))
            case NSFileProviderErrorDomain: $0.code == NSFileProviderError.serverUnreachable.rawValue
            case NSCocoaErrorDomain:
                [CocoaError.ubiquitousFileUnavailable, .ubiquitousFileUbiquityServerNotAvailable]
                    .contains(CocoaError.Code(rawValue: $0.code))
            case NSPOSIXErrorDomain: [Int(ETIMEDOUT), Int(EDEADLK)].contains($0.code)
            default: false
            }
        }
    }

    private static let networkErrors: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost,
        .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff,
    ]

    /// `error`, then the errors under it, which say what caused it.
    static func chain(_ error: any Error) -> [NSError] {
        [error as NSError] + (error as NSError).underlyingErrors.flatMap(chain)
    }
}

/// A file that is there and that the reader can't read, although no folder the owner could grant would
/// help: the document itself, or a file a page of it may read (LOCALFILES-5.1). It is neither missing
/// nor out of reach, so the reader says why and offers no folder (DOCUMENTS-12.1, LINKS-15.1).
struct UnreadableFile: Error {
    /// Why, as the page says it (DOCUMENTS-13.1, DOCUMENTS-14.1).
    let reason: String

    init(_ file: URL, because error: any Error) {
        if FileReading.isOutOfReach(error) {
            reason = MessagePage.noPermission
        } else if FileReading.isFailedDownload(error) || Self.isNotOnTheDevice(file) {
            reason = MessagePage.notDownloaded
        } else {
            reason = error.localizedDescription
        }
    }

    /// Whether only the name and size of `file` are on the device, and its contents still with iCloud
    /// Drive or another provider.
    private static func isNotOnTheDevice(_ file: URL) -> Bool {
        var info = stat()
        return stat(file.path, &info) == 0 && info.st_flags & UInt32(SF_DATALESS) != 0
    }
}

/// Where a file or folder really is: its path with `.` and `..` resolved and every symbolic link
/// followed, as the system resolves it when it opens the file, so two spellings of one place,
/// such as `/var` and `/private/var` on a device, are the same place (LOCALFILES-5.1).
struct RealPlace {
    let url: URL
    let components: [String]

    /// A path the system has already resolved, such as an open file's `F_GETPATH`.
    init(resolvedPath: String) {
        url = URL(filePath: resolvedPath)
        components = url.pathComponents
    }

    /// Nil when the system can't resolve the path, as for a file that doesn't exist or is out of reach.
    init?(_ url: URL) {
        guard let path = url.withUnsafeFileSystemRepresentation({ $0.flatMap { realpath($0, nil) } }) else {
            return nil
        }
        defer { free(path) }
        self.url = URL(filePath: String(cString: path))
        components = self.url.pathComponents
    }

    /// Whether this is `folder`, where it really is, or anywhere below it.
    func isIn(_ folder: URL) -> Bool {
        RealPlace(folder).map { components.starts(with: $0.components) } ?? false
    }
}

#if DEBUG
    /// The test hook ADR-0004 calls for: with the launch argument `-SimulateSandbox`, files are
    /// readable as iOS allows on a device. The simulator does not enforce the sandbox for files
    /// outside the app, so then only the opened document, the app's bundle and container, and the
    /// granted folders are readable; any other read fails as on a device, and the app can't look at
    /// what is there either. Debug builds only.
    enum SandboxSimulation {
        static let isOn = ProcessInfo.processInfo.arguments.contains("-SimulateSandbox")

        static func allows(_ file: URL, document: URL, grants: FolderGrants) -> Bool {
            file.standardizedFileURL == document.standardizedFileURL
                || FolderGrants.folder(Bundle.main.bundleURL, holds: file)
                || FolderGrants.folder(URL(filePath: NSHomeDirectory(), directoryHint: .isDirectory), holds: file)
                || grants.covers(file)
        }
    }
#endif
