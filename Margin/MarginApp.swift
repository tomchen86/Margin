import SwiftUI

@main
struct MarginApp: App {
    #if DEBUG
        init() {
            LaunchDocument.openIfAsked()
            LaunchDocument.shareCopyIfAsked()
            LaunchDocument.appearanceIfAsked()
        }
    #endif

    var body: some Scene {
        DocumentGroup(viewing: ViewerDocument.self) { file in
            DocumentView(fileURL: file.fileURL)
        }
    }
}
