import SwiftUI
import UIKit

/// The `View in Margin` action (ADR-0006): shows the file another app shared in ``ViewerSheet``,
/// over that app, until the owner taps `Done`.
final class ActionViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let sheet = UIHostingController(
            rootView: ViewerSheet(
                file: { await SharedFile.url(in: items) },
                done: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }))
        addChild(sheet)
        sheet.view.frame = view.bounds
        sheet.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(sheet.view)
        sheet.didMove(toParent: self)
    }
}
