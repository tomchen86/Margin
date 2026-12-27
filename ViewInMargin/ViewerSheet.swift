import MarginReader
import SwiftUI
import WebKit

/// The sheet `View in Margin` shows over the app that shared a file: the file, shown by the reader
/// the app uses and titled with its name, with `Done`, `Contents` for a Markdown page with headings,
/// and a `More` menu that finds in the page and switches a Markdown or HTML page between its
/// rendered page and its source. Nothing in it leaves the sheet: no Share, no `Go Back`, no folder
/// access, and tapped links to files, the web, or other apps go nowhere (VIEW-10.1, VIEW-12.2). While no
/// file comes, it shows a page that says why, untitled, with `Done` and Find (VIEW-17.1).
struct ViewerSheet: View {
    /// The shared file, once the share sheet hands it over. Asks for it each time it is called.
    let file: () async throws -> URL
    let done: () -> Void

    @State private var reader: Reader?
    @State private var noFile: NoFilePage?
    /// Whether the share sheet has been asked for the file and hasn't answered yet.
    @State private var isAsking = false
    @State private var isFinding = false
    @State private var isShowingContents = false

    var body: some View {
        NavigationStack {
            Group {
                if let page = reader?.page ?? noFile?.page {
                    WebView(page)
                        .findNavigator(isPresented: $isFinding)
                        .id(ObjectIdentifier(page))
                } else {
                    Color(.systemBackground)
                }
            }
            .navigationTitle(reader?.shownName ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: done)
                }
                if let reader, !reader.headings.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Contents", systemImage: "list.bullet") { isShowingContents = true }
                            .popover(isPresented: $isShowingContents) {
                                TableOfContents(headings: reader.headings) { heading in
                                    isShowingContents = false
                                    Task { await reader.go(to: heading) }
                                }
                                .frame(minWidth: 320, idealWidth: 360, minHeight: 320, idealHeight: 520)
                                .presentationCompactAdaptation(.sheet)
                                .presentationDetents([.medium, .large])
                            }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis") {
                        Button("Find", systemImage: "magnifyingglass") { isFinding = true }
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
        }
        .task { if reader == nil, noFile == nil { await open() } }
    }

    /// Asks for the shared file and shows it, or the page that says why none came, whose `Try Again`
    /// does this once more (VIEW-18.1), but not while the share sheet is still being asked.
    private func open() async {
        guard !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        let url: URL
        do {
            url = try await file()
        } catch {
            let noFile = noFile ?? NoFilePage { Task { await open() } }
            self.noFile = noFile
            noFile.show(because: error)
            return
        }
        // What the find bar found is on the page before.
        isFinding = false
        let reader = Reader(sharedFile: url)
        self.reader = reader
        try? await reader.load()
    }

    /// Shows the source of the page, or its rendered page, from the top. The find bar closes, as
    /// what it found is on the other page.
    private func show(source: Bool, of reader: Reader) {
        isFinding = false
        Task { try? await reader.showSource(source) }
    }
}
