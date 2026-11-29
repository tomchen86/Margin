import MarginReader
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// An open document, shown by the reader, with an offer of folder access when its page tries to
/// load files iOS keeps out of reach, and a `More` menu in the toolbar that finds in the page, shares
/// the document's file, and switches a Markdown or HTML document between its rendered page and its
/// source.
struct DocumentView: View {
    let fileURL: URL?

    @State private var reader: Reader?
    @State private var isPickingFolder = false
    @State private var offeredFolder: URL?
    @State private var isFinding = false

    var body: some View {
        Group {
            if let reader {
                FindKeyCommand(find: { isFinding = true }) {
                    WebView(reader.page)
                        .findNavigator(isPresented: $isFinding)
                        .safeAreaInset(edge: .bottom) {
                            if let folder = reader.folderToOffer {
                                Button("Allow Access to “\(folder.lastPathComponent)”") {
                                    offeredFolder = folder
                                    isPickingFolder = true
                                }
                                .buttonStyle(.borderedProminent)
                                .padding(.bottom, 8)
                            }
                        }
                }
                // The page runs under the bars, as on its own. The controller inside passes the safe
                // area, the offer below included, on to the web view.
                .ignoresSafeArea()
            } else {
                Color(.systemBackground)
            }
        }
        // The system's title menu offers Rename, and Margin never changes a file.
        .toolbarTitleMenu { EmptyView() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Find", systemImage: "magnifyingglass") { isFinding = true }
                    // The file itself, as it is on disk, not the page rendered from it.
                    if let fileURL { ShareLink(item: fileURL) }
                    if let reader, reader.hasSource {
                        if reader.isShowingSource {
                            Button("View Rendered", systemImage: "doc.richtext") { show(source: false, of: reader) }
                        } else {
                            Button("View Source", systemImage: "chevron.left.forwardslash.chevron.right") {
                                show(source: true, of: reader)
                            }
                        }
                    }
                }
            }
        }
        .fileImporter(isPresented: $isPickingFolder, allowedContentTypes: [.folder]) { result in
            guard case .success(let folder) = result, let reader else { return }
            try? FolderGrants.shared.grant(folder)
            Task { try? await reader.load(showingSource: reader.isShowingSource) }
        }
        .fileDialogDefaultDirectory(offeredFolder)
        .task {
            guard reader == nil, let fileURL else { return }
            let reader = Reader(documentURL: fileURL)
            self.reader = reader
            try? await reader.load()
        }
    }

    /// Shows the document's source, or its rendered page, from the top. The find bar closes, as
    /// what it found is on the other page.
    private func show(source: Bool, of reader: Reader) {
        isFinding = false
        Task { try? await reader.load(showingSource: source) }
    }
}
