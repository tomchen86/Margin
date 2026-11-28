import SwiftUI

@main
struct MarginApp: App {
    #if DEBUG
        init() {
            LaunchDocument.openIfAsked()
        }
    #endif

    var body: some Scene {
        DocumentGroup(viewing: ViewerDocument.self) { file in
            DocumentView(fileURL: file.fileURL)
        }
    }
}
