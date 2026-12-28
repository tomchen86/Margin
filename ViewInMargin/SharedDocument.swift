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
    /// What waits for the share sheet to hand over the file, and then for the page to show it.
    private var opening: Task<Void, Never>?
    private var isClosed = false

    init(items: [NSExtensionItem], keepingCopiesIn copies: KeptCopies) {
        self.items = items
        self.copies = copies
    }

    /// Asks for the shared file and shows it, or the page that says why none came, whose `Try Again`
    /// does this once more (VIEW-18.1), but not while the share sheet is still being asked.
    func open() {
        guard opening == nil, !isClosed else { return }
        opening = Task {
            await show()
            opening = nil
        }
    }

    private func show() async {
        do {
            let file = try await SharedFile.url(in: items, keepingCopiesIn: copies)
            try Task.checkCancellation()
            let reader = Reader(sharedFile: file)
            self.reader = reader
            noFile = nil
            try? await reader.load()
        } catch {
            // Whatever has come of the file by then, be it a part of a copy, goes too.
            guard !isClosed else { return copies.removeOwn() }
            let noFile = noFile ?? NoFilePage { [weak self] in self?.open() }
            self.noFile = noFile
            noFile.show(because: error)
        }
    }

    /// Ends the page, and the wait for the file, as the sheet has closed for good.
    func close() {
        isClosed = true
        opening?.cancel()
        reader?.close()
        reader = nil
        noFile = nil
    }
}
