import SwiftUI
import UIKit

/// The `View in Margin` action (ADR-0006): shows the file another app shared in ``ViewerSheet``,
/// over that app, until the owner taps `Done`, which also removes the copy of the file it kept, if
/// the file was handed over as a copy.
final class ActionViewController: UIViewController {
    /// What the sheet shows, until it closes.
    private var document: SharedDocument?
    private weak var scene: UIScene?

    override func viewDidLoad() {
        super.viewDidLoad()
        // Copies an earlier run left more than a day ago, as after a crash or after its sheet closed
        // without Done, such as by a tap beside it on iPad (VIEW-16.2).
        KeptCopies.removeOld()
        let copies = KeptCopies()
        let document = SharedDocument(
            items: extensionContext?.inputItems as? [NSExtensionItem] ?? [], keepingCopiesIn: copies)
        self.document = document
        let sheet = UIHostingController(
            rootView: ViewerSheet(
                document: document,
                done: { [weak self] in
                    copies.removeOwn()
                    self?.close()
                }))
        addChild(sheet)
        sheet.view.frame = view.bounds
        sheet.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(sheet.view)
        sheet.didMove(toParent: self)
    }

    /// Asks for the file only now that the sheet has its size: at first iOS lays it out as large as the app's window. On
    /// an iPad with windows, WebKit holds a page whose view changes its size until the page has drawn, and a script that
    /// never ends never lets it, so the page would live on after the sheet (VIEW-20.1).
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard let document, document.reader == nil, document.noFile == nil else { return }
        document.open()
    }

    /// iOS closes the sheet after a tap beside it on an iPad without asking the extension, whose scene then ends. No
    /// other sign is as safe: the extension goes to the background with the Home Screen too, and its view can disappear
    /// under a video in full screen (VIEW-20.1, VIEW-21.1).
    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        guard scene == nil, let scene = view.window?.windowScene else { return }
        self.scene = scene
        NotificationCenter.default.addObserver(
            self, selector: #selector(sceneDidDisconnect), name: UIScene.didDisconnectNotification, object: scene)
    }

    @objc private func sceneDidDisconnect(_ notification: Notification) { close() }

    /// Ends the page the sheet showed, and the extension's work. A picture of the sheet stays, which iOS slides away.
    private func close() {
        guard let document else { return }
        self.document = nil
        if let picture = view.snapshotView(afterScreenUpdates: false) { view.addSubview(picture) }
        document.close()
        extensionContext?.completeRequest(returningItems: nil)
    }
}
