import Foundation
import UniformTypeIdentifiers

/// The file the share sheet hands the extension.
nonisolated enum SharedFile {
    /// The kinds of document DOCUMENTS-1.2 opens, matched by conformance as the app matches them.
    /// The activation rule in Info.plist names the same types.
    static let documentTypes: [UTType] = [
        UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText),
        .html, .json, .yaml, .xml, .plainText,
    ]

    /// The first shared file of a kind the app opens (VIEW-15.1): the original, read in place where
    /// the sharing app allows it, as Files does, or else a copy kept in `copies` (VIEW-16.2). Throws
    /// what kept the sharing app from handing the file over, or the extension from keeping the copy, or
    /// ``NotProvided`` (VIEW-17.1).
    static func url(in items: [NSExtensionItem], keepingCopiesIn copies: KeptCopies) async throws -> URL {
        for attachment in items.flatMap({ $0.attachments ?? [] }) {
            guard
                let type = attachment.registeredTypeIdentifiers.first(where: { identifier in
                    UTType(identifier).map { type in documentTypes.contains(where: type.conforms) } ?? false
                })
            else { continue }
            return try await load(attachment, as: type, keepingCopiesIn: copies)
        }
        throw NotProvided()
    }

    /// No file came, and nothing says why.
    struct NotProvided: Error {}

    private static func load(_ attachment: NSItemProvider, as type: String, keepingCopiesIn copies: KeptCopies)
        async throws -> URL
    {
        try await withCheckedThrowingContinuation { continuation in
            _ = attachment.loadInPlaceFileRepresentation(forTypeIdentifier: type) { url, isInPlace, error in
                continuation.resume(
                    with: Result {
                        guard let url else { throw error ?? NotProvided() }
                        // A file not in place is a copy that is deleted when this returns.
                        return isInPlace ? url : try copies.keep(url)
                    })
            }
        }
    }
}
