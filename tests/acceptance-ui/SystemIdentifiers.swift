import XCTest

/// The private names iOS gives its own interface and storage, which the UI tests have no public way
/// around (#87, #119): the share sheet, its captions, the system find bar, the full-screen player,
/// and the containers on the simulator. Each is written here once, and every test finds it through here, so an iOS update
/// that renames one fails in one place, with a message that names it.
enum SystemID: String, CaseIterable {
    /// The system share sheet.
    case shareSheet = "ActivityListView"
    /// The share sheet's caption naming the item shared.
    case shareSheetTitle = "LP.CaptionBar.TopCaption"
    /// The share sheet's caption below it, with the item's kind and size.
    case shareSheetDetail = "LP.CaptionBar.BottomCaption"
    /// Each entry in the share sheet's row of actions, such as Copy or `View in Margin`, View More
    /// last when they don't all fit.
    case shareSheetAction = "actionGroupCell"
    /// The area around a popover, such as the share sheet on iPad, that closes it when tapped.
    case popoverDismissRegion = "PopoverDismissRegion"
    /// The Files app's More menu, which offers Select.
    case filesMoreMenu = "OverflowBarButtonItem"
    /// The system find bar's search field.
    case findField = "find.searchField"
    /// The system find bar's count of matches, such as `1 of 3`.
    case findResult = "find.resultLabel"
    /// The button that closes the system find bar.
    case findDone = "find.doneButton"
    /// The button that goes up a level in the system document browser.
    case browserBackButton = "BackButton"
    /// The button that closes the system's full-screen video player.
    case fullScreenClose = "Close Button"

    /// What it is, for a failure message.
    var what: String {
        switch self {
        case .shareSheet: "the system share sheet"
        case .shareSheetTitle: "the share sheet's title caption"
        case .shareSheetDetail: "the share sheet's detail caption"
        case .shareSheetAction: "an action in the share sheet's row"
        case .popoverDismissRegion: "the area around a popover"
        case .filesMoreMenu: "the Files app's More menu"
        case .findField: "the system find bar's search field"
        case .findResult: "the system find bar's count of matches"
        case .findDone: "the system find bar's button that closes it"
        case .browserBackButton: "the document browser's button up a level"
        case .fullScreenClose: "the full-screen player's button that closes it"
        }
    }

    /// The kind of element it is.
    var type: XCUIElement.ElementType {
        switch self {
        case .shareSheet, .popoverDismissRegion: .other
        case .shareSheetTitle, .shareSheetDetail: .any
        case .filesMoreMenu, .browserBackButton, .findDone, .fullScreenClose: .button
        case .shareSheetAction: .cell
        case .findField: .searchField
        case .findResult: .staticText
        }
    }

    /// The first element below `root` that iOS names with this identifier.
    func element(in root: XCUIElement) -> XCUIElement {
        root.descendants(matching: type)[rawValue].firstMatch
    }

    /// A failure message for an element that did not appear: what the test expected, and that iOS
    /// may have renamed the identifier it looks for, if the element did show.
    func missing(_ expected: String, within timeout: TimeInterval) -> String {
        "\(expected): nothing iOS identifies as “\(rawValue)”, \(what), appeared within \(Int(timeout)) s. "
            + "If it did show, iOS may have renamed it: update SystemID.\(self) in SystemIdentifiers.swift."
    }
}

extension XCUIElement {
    /// The first element below this one that iOS identifies as `id`.
    func system(_ id: SystemID) -> XCUIElement {
        id.element(in: self)
    }

    /// Checks that the element iOS identifies as `id` appears below this one within `timeout`
    /// seconds, failing with a message that says what was expected and names the identifier, and
    /// returns it.
    @discardableResult
    func assertSystem(
        _ id: SystemID, _ expected: String, timeout: TimeInterval, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let element = system(id)
        XCTAssertTrue(
            element.waitForExistence(timeout: timeout), id.missing(expected, within: timeout), file: file, line: line)
        return element
    }
}

/// The containers iOS keeps apps' and extensions' files in on the simulator, which the test runner
/// can read and write. iOS names each container's owner only in a metadata file of its own.
enum SystemContainers {
    /// The metadata file in each container, and its key for the owner's identifier.
    static let metadataFile = ".com.apple.mobile_container_manager.metadata.plist"
    static let ownerKey = "MCMMetadataIdentifier"

    /// The container in `folder` whose metadata names `owner`, or nil when there is none.
    static func container(of owner: String, in folder: URL) -> URL? {
        let containers =
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return containers.first { container in
            NSDictionary(contentsOf: container.appending(path: metadataFile))?[ownerKey] as? String == owner
        }
    }

    /// A failure message for a container that wasn't found: what the test looked for, and that iOS
    /// may have changed how it names containers.
    static func missing(_ owner: String, in folder: URL) -> String {
        "no container in \(folder.path) names \(owner) under \(ownerKey) in \(metadataFile). If the "
            + "owner has run, iOS may have changed its containers' metadata: update SystemContainers."
    }
}
