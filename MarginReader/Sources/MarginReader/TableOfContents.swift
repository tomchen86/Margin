import SwiftUI

/// The headings of the page shown, each a button that goes to it, indented a step for each level it
/// is deeper than the shallowest the page uses (READING-9.2). The app and the `View in Margin`
/// extension show it from their `Contents` button, and a swipe or a tap outside closes it (READING-16.1).
public struct TableOfContents: View {
    let headings: [Reader.Heading]
    let go: (Reader.Heading) -> Void

    /// How far in each level deeper starts.
    private static let step: CGFloat = 20

    public init(headings: [Reader.Heading], go: @escaping (Reader.Heading) -> Void) {
        self.headings = headings
        self.go = go
    }

    public var body: some View {
        let shallowest = headings.map(\.level).min() ?? 1
        NavigationStack {
            List(headings) { heading in
                Button {
                    go(heading)
                } label: {
                    Text(heading.text)
                        .foregroundStyle(.primary)
                        .padding(.leading, CGFloat(heading.level - shallowest) * Self.step)
                }
                // Opaque, so the page behind a sheet or popover's glass never shows through a row.
                .listRowBackground(Color(.systemBackground))
                // Said after the heading's text, as VoiceOver says a web page's heading level
                // (READING-13.1).
                .accessibilityValue(Text("Heading level \(heading.level)"))
            }
            .listStyle(.plain)
            .navigationTitle("Contents")
            .navigationBarTitleDisplayMode(.inline)
            // The system adds a Back button of its own, though there is no list to go back to.
            .navigationBarBackButtonHidden()
        }
    }
}
