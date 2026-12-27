import Foundation

/// The copies the extension keeps of files the share sheet hands it as copies rather than in place,
/// as Mail and Messages do (VIEW-16.2). They are all in one folder of the extension's temporary
/// directory that holds nothing else, each run's in a folder of its own. A run removes its own once
/// the owner taps Done, and at its start removes those earlier runs made more than 24 hours before,
/// as after a crash or after a sheet closed another way, such as by a tap beside it on iPad. Nothing
/// else in the extension's storage is touched, nor a newer run's copy, which another sheet may still
/// show.
nonisolated struct KeptCopies: Sendable {
    /// The folder every run keeps its copies in.
    static let folder = FileManager.default.temporaryDirectory.appending(
        path: "Shared copies", directoryHint: .isDirectory)
    /// How long a run's copies stay after the run ends without the owner tapping Done.
    static let longest: TimeInterval = 24 * 60 * 60

    /// This run's own folder, made when it keeps its first copy.
    let run = Self.folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    /// A copy of `file`, under its own name, in this run's folder.
    func keep(_ file: URL) throws -> URL {
        let copy = run.appending(path: file.lastPathComponent)
        try FileManager.default.createDirectory(at: run, withIntermediateDirectories: true)
        // What an earlier try could copy of it, as before the disk was full, would be in the way.
        try? FileManager.default.removeItem(at: copy)
        try FileManager.default.copyItem(at: file, to: copy)
        return copy
    }

    /// Removes this run's copies.
    func removeOwn() {
        try? FileManager.default.removeItem(at: run)
    }

    /// Removes the folders of earlier runs made more than ``longest`` before `now`, as their file
    /// dates tell: a run's folder is made when it keeps its copy, and a copy's own dates may be the
    /// shared file's.
    static func removeOld(now: Date = .now) {
        let keys: Set<URLResourceKey> = [.creationDateKey, .contentModificationDateKey]
        let runs =
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        for run in runs {
            guard let values = try? run.resourceValues(forKeys: keys),
                let made = values.creationDate ?? values.contentModificationDate,
                now.timeIntervalSince(made) > longest
            else { continue }
            try? FileManager.default.removeItem(at: run)
        }
    }
}
