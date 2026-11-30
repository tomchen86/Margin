import Foundation

/// The one way the reader reads a file from disk: the document, or a file its page loads.
enum FileReading {
    /// The contents of `file`, read for the page of `document`. Reading the document uses its
    /// security scope; a file in a granted folder is readable through the grant.
    ///
    /// Any other file is served only from where it really is in the document's folder, a granted
    /// folder, or Margin's own folder (LOCALFILES-5.1). A file iOS keeps out of reach still throws
    /// iOS's own error, so its folder is offered (LOCALFILES-2.1); one the app can read anywhere
    /// else is answered as missing.
    static func data(of file: URL, document: URL, grants: FolderGrants) throws -> Data {
        #if DEBUG
            if SandboxSimulation.isOn, !SandboxSimulation.allows(file, document: document, grants: grants) {
                throw CocoaError(.fileReadNoPermission, userInfo: [NSURLErrorKey: file, NSFilePathErrorKey: file.path])
            }
        #endif
        if file.standardizedFileURL == document.standardizedFileURL {
            let scoped = document.startAccessingSecurityScopedResource()
            defer { if scoped { document.stopAccessingSecurityScopedResource() } }
            return try Data(contentsOf: document)
        }
        if let place = RealPlace(file),
            place.isIn(document.deletingLastPathComponent()) || place.isIn(marginsOwnFolder)
                || grants.reallyHold(place)
        {
            return try Data(contentsOf: place.url)
        }
        // iOS's own answer for a file it keeps out of reach or that doesn't exist; otherwise missing.
        _ = try Data(contentsOf: file)
        throw CocoaError(.fileReadNoSuchFile, userInfo: [NSURLErrorKey: file, NSFilePathErrorKey: file.path])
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
