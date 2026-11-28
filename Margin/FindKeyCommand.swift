import SwiftUI
import UIKit

/// Hosts `content` in a view controller that answers ⌘F with `find`.
///
/// A key command on a view controller reaches the reader whatever inside it has focus, the web
/// view included, and adds nothing to the screen or the accessibility tree.
struct FindKeyCommand<Content: View>: UIViewControllerRepresentable {
    let find: () -> Void
    @ViewBuilder let content: Content

    func makeUIViewController(context: Context) -> Controller {
        Controller(rootView: content, find: find)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.rootView = content
        controller.find = find
    }

    final class Controller: UIHostingController<Content> {
        var find: () -> Void

        init(rootView: Content, find: @escaping () -> Void) {
            self.find = find
            super.init(rootView: rootView)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override var canBecomeFirstResponder: Bool { true }

        override var keyCommands: [UIKeyCommand]? {
            let command = UIKeyCommand(
                title: "Find", action: #selector(findInPage), input: "f", modifierFlags: .command)
            command.wantsPriorityOverSystemBehavior = true
            return [command]
        }

        @objc private func findInPage() { find() }

        // Until something inside takes focus, the document browser holds it and ⌘F goes nowhere.
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            becomeFirstResponder()
        }
    }
}
