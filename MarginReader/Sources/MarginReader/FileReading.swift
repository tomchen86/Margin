import Foundation

/// The one way the reader reads a file from disk: the document, or a file its page loads.
enum FileReading {
    /// The contents of `file`, read for the page of `document`. Reading the document uses its
    /// security scope; a file in a granted folder is readable through the grant.
    ///
    /// Any other file is served only from where it really is in the document's folder, a granted
    /// folder, or Margin's own folder (LOCALFILES-5.1), and only if it is a regular file
    /// (LOCALFILES-8.1). A folder there throws an error that is neither missing nor out of reach,
    /// so a link to it shows that the reader can't show it.
    ///
    /// A regular file iOS keeps out of reach in the document's location still throws iOS's own
    /// error, so its folder is offered (LOCALFILES-2.2); anything else, including a file the app
    /// can read anywhere else, is answered as missing.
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
                throw outOfReachOrMissing(file, document: document)
            }
        #endif
        if file.standardizedFileURL == document.standardizedFileURL {
            let scoped = document.startAccessingSecurityScopedResource()
            defer { if scoped { document.stopAccessingSecurityScopedResource() } }
            return try Data(contentsOf: document)
        }
        // Non-blocking, so opening a pipe doesn't wait for a writer.
        let descriptor = open(file.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            let code = errno
            if code == EPERM || code == EACCES { throw outOfReachOrMissing(file, document: document) }
            throw missing(file)
        }
        defer { close(descriptor) }
        var info = stat()
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fstat(descriptor, &info) == 0, fcntl(descriptor, F_GETPATH, &path) != -1 else { throw missing(file) }
        let place = RealPlace(resolvedPath: String(cString: path))
        guard
            place.isIn(document.deletingLastPathComponent()) || place.isIn(marginsOwnFolder)
                || grants.reallyHold(place)
        else { throw missing(file) }
        switch info.st_mode & S_IFMT {
        case S_IFREG: break
        case S_IFDIR: throw POSIXError(.EISDIR, userInfo: [NSURLErrorKey: file, NSFilePathErrorKey: file.path])
        default: throw missing(file)
        }
        try betweenCheckAndRead()
        return try FileHandle(fileDescriptor: descriptor, closeOnDealloc: false).readToEnd() ?? Data()
    }

    /// iOS's error for a file it keeps out of reach, when that file is one whose folder the owner
    /// could grant: a regular file in the document's location (LOCALFILES-2.2). Anything else is
    /// missing (LOCALFILES-8.1).
    private static func outOfReachOrMissing(_ file: URL, document: URL) -> CocoaError {
        var info = stat()
        // A file iOS keeps out of reach usually can't be looked at either: it counts as regular.
        let isRegular = stat(file.path, &info) != 0 || info.st_mode & S_IFMT == S_IFREG
        guard isRegular, isInLocation(file, of: document) else { return missing(file) }
        return CocoaError(.fileReadNoPermission, userInfo: [NSURLErrorKey: file, NSFilePathErrorKey: file.path])
    }

    private static func missing(_ file: URL) -> CocoaError {
        CocoaError(.fileReadNoSuchFile, userInfo: [NSURLErrorKey: file, NSFilePathErrorKey: file.path])
    }

    /// The folders that start a location: a file provider's folder, which holds On My iPhone or a
    /// provider's files, and iCloud Drive's, whose top level the picker shows with the apps'
    /// iCloud folders.
    static let locationFolderNames: Set<String> = ["File Provider Storage", "Mobile Documents"]

    /// Whether `file` lies in the document's location: the top folder the system folder picker
    /// shows for the place the document is in (LOCALFILES-2.2). Found from the path: the nearest
    /// folder above the document named in ``locationFolderNames``, or else the document's own
    /// folder. The system's own answer, from the file provider, is left to a device check.
    static func isInLocation(_ file: URL, of document: URL) -> Bool {
        let folder = document.deletingLastPathComponent().standardizedFileURL.pathComponents
        let top = folder.lastIndex(where: locationFolderNames.contains).map { Array(folder[...$0]) } ?? folder
        return file.standardizedFileURL.pathComponents.starts(with: top)
    }

    /// Margin's own folder, the app's Documents folder, which Files shows as On My iPhone › Margin.
    static var marginsOwnFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Whether `error` means the file does not exist.
    static func isMissing(_ error: any Error) -> Bool {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain, error.code == CocoaError.fileReadNoSuchFile.rawValue {
            return true
        }
        if error.domain == NSPOSIXErrorDomain, error.code == Int(ENOENT) {
            return true
        }
        return (error.userInfo[NSUnderlyingErrorKey] as? NSError).map(isMissing) ?? false
    }

    /// Whether `error` means iOS keeps the file out of the app's reach, as opposed to the file not
    /// existing or not being readable for another reason.
    static func isOutOfReach(_ error: any Error) -> Bool {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain, error.code == CocoaError.fileReadNoPermission.rawValue {
            return true
        }
        if error.domain == NSPOSIXErrorDomain, error.code == Int(EPERM) || error.code == Int(EACCES) {
            return true
        }
        return (error.userInfo[NSUnderlyingErrorKey] as? NSError).map(isOutOfReach) ?? false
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
    /// granted folders are readable; any other read fails as on a device. Debug builds only.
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
