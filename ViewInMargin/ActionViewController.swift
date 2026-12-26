import SwiftUI
import UIKit

/// The `View in Margin` action (ADR-0006): shows the file another app shared in ``ViewerSheet``,
/// over that app, until the owner taps `Done`, which also removes the copy of the file it kept, if
/// the file was handed over as a copy.
final class ActionViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        // Copies an earlier run left more than a day ago, as after a crash or after its sheet closed
        // without Done, such as by a tap beside it on iPad (VIEW-16.2).
        KeptCopies.removeOld()
        let copies = KeptCopies()
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let sheet = UIHostingController(
            rootView: ViewerSheet(
                file: { try await SharedFile.url(in: items, keepingCopiesIn: copies) },
                done: { [weak self] in
                    copies.removeOwn()
                    self?.extensionContext?.completeRequest(returningItems: nil)
                }))
        addChild(sheet)
        sheet.view.frame = view.bounds
        sheet.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(sheet.view)
        sheet.didMove(toParent: self)
    }
}
