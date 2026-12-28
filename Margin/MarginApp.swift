import SwiftUI

@main
struct MarginApp: App {
    init() {
        BrowserBar.hideInNewWindows()
        #if DEBUG
            LaunchDocument.openIfAsked()
            LaunchDocument.shareCopyIfAsked()
            LaunchDocument.appearanceIfAsked()
        #endif
    }

    var body: some Scene {
        DocumentGroup(viewing: ViewerDocument.self) { file in
            DocumentView(fileURL: file.fileURL)
        }
    }
}
