import Foundation
import UniformTypeIdentifiers

/// The file the share sheet hands the extension.
nonisolated enum SharedFile {
    /// The kinds of document DOCUMENTS-1.1 opens, matched by conformance as the app matches them.
    /// The activation rule in Info.plist names the same types.
    static let documentTypes: [UTType] = [
        UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText),
        .html, .json, .yaml, .xml, .plainText,
    ]

    /// The first shared file of a kind the app opens (VIEW-15.1): the original, read in place where
    /// the sharing app allows it, as Files does, or else a copy the extension keeps. Nil if none
    /// loads.
    static func url(in items: [NSExtensionItem]) async -> URL? {
        for attachment in items.flatMap({ $0.attachments ?? [] }) {
            guard
                let type = attachment.registeredTypeIdentifiers.first(where: { identifier in
                    UTType(identifier).map { type in documentTypes.contains(where: type.conforms) } ?? false
                })
            else { continue }
            return await load(attachment, as: type)
        }
        return nil
    }

    private static func load(_ attachment: NSItemProvider, as type: String) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = attachment.loadInPlaceFileRepresentation(forTypeIdentifier: type) { url, isInPlace, _ in
                // A file not in place is a copy that is deleted when this returns.
                continuation.resume(returning: isInPlace ? url : url.flatMap(keptCopy))
            }
        }
    }

    /// A copy of `file`, under its own name, in a folder of its own in the extension's temporary
    /// directory.
    private static func keptCopy(of file: URL) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        let copy = folder.appending(path: file.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: file, to: copy)
            return copy
        } catch {
            return nil
        }
    }
}
