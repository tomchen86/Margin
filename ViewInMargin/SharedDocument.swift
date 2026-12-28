import Foundation
import MarginReader
import Observation

/// What the sheet shows: the file the share sheet hands over, by the reader the app uses, or the page that says why
/// none came, until ``close()``. It belongs to the extension and not to the sheet's view, as only the extension hears
/// of every way in which iOS closes the sheet (VIEW-20.1).
@Observable
final class SharedDocument {
    private(set) var reader: Reader?
    private(set) var noFile: NoFilePage?

    private let items: [NSExtensionItem]
    private let copies: KeptCopies
    /// Whether the share sheet has been asked for the file and hasn't answered yet.
    private var isAsking = false
    private var isClosed = false

    init(items: [NSExtensionItem], keepingCopiesIn copies: KeptCopies) {
        self.items = items
        self.copies = copies
    }

    /// Asks for the shared file and shows it, or the page that says why none came, whose `Try Again`
    /// does this once more (VIEW-18.1), but not while the share sheet is still being asked.
    func open() async {
        guard !isAsking, !isClosed else { return }
        isAsking = true
        defer { isAsking = false }
        do {
            let file = try await SharedFile.url(in: items, keepingCopiesIn: copies)
            // The share sheet can take its time, whether or not anybody still waits for the file.
            guard !isClosed else { return copies.removeOwn() }
            let reader = Reader(sharedFile: file)
            self.reader = reader
            noFile = nil
            try? await reader.load()
        } catch {
            guard !isClosed else { return }
            let noFile = noFile ?? NoFilePage { [weak self] in Task { await self?.open() } }
            self.noFile = noFile
            noFile.show(because: error)
        }
    }

    /// Ends the page, as the sheet has closed for good.
    func close() {
        isClosed = true
        reader?.close()
        reader = nil
        noFile = nil
    }
}
