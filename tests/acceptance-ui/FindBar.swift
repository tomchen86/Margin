import XCTest

/// The system find bar, opened with ⌘F.
extension DocumentBrowser {
    /// How many times ``openFindBarWithCommandF(file:line:)`` presses ⌘F before it gives up, and how
    /// long it waits for the bar after each press.
    static let commandFPresses = 20
    static let commandFWait: TimeInterval = 1.5

    /// Presses ⌘F until the system find bar opens, waiting ``commandFWait`` for it after each press,
    /// up to ``commandFPresses`` presses, and returns its search field.
    ///
    /// A ⌘F that XCUITest presses can be lost, and it is no fault of Margin's (#72): UIKit registers
    /// an app's ⌘ shortcuts with the system only while a hardware keyboard is attached, and XCUITest
    /// attaches its keyboard for each key it presses and detaches it right after. A ⌘F that arrives
    /// before Margin has registered goes to the system and is dropped, and that press is what makes
    /// Margin register, so the next one usually opens the bar. No wait can stand in for the press. A
    /// real keyboard stays attached. Code where ⌘F never works still fails.
    ///
    /// Press Escape before tapping the page. In six runs on one simulator, the bar opened by the 5th
    /// press with Escape first, and only by the 9th without it; in #81's review it took up to 8 with
    /// Escape first. The limit leaves room above that.
    func openFindBarWithCommandF(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let field = app.system(.findField)
        for _ in 1...Self.commandFPresses {
            app.typeKey("f", modifierFlags: .command)
            if field.waitForExistence(timeout: Self.commandFWait) { return field }
        }
        XCTFail(
            SystemID.findField.missing(
                "⌘F opens the system find bar, pressed \(Self.commandFPresses) times",
                within: Double(Self.commandFPresses) * Self.commandFWait),
            file: file, line: line)
        return field
    }

    /// Chooses Find in the toolbar's `More` menu.
    func chooseFind(file: StaticString = #filePath, line: UInt = #line) {
        let more = app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let find = app.buttons["Find"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 5), "the More menu offers Find", file: file, line: line)
        find.tap()
    }

    /// Closes the system find bar with its own button, and returns once it has closed.
    func closeFindBar(file: StaticString = #filePath, line: UInt = #line) {
        app.assertSystem(.findDone, "the find bar can be closed", timeout: 10, file: file, line: line).tap()
        XCTAssertTrue(
            app.system(.findField).waitForNonExistence(timeout: 10), "the find bar closes", file: file, line: line)
    }

    /// Checks that the system find bar is open, types `text`, and waits for it to report `count`.
    func assertFinds(_ text: String, count: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.assertSystem(.findField, "the system find bar opens", timeout: 10, file: file, line: line)
        field.typeText(text)
        let result = app.assertSystem(
            .findResult, "the find bar reports its matches", timeout: 10, file: file, line: line)
        let counted = NSPredicate(format: "label == %@", count)
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: counted, object: result)], timeout: 10),
            .completed, "the find bar shows \(count), not \(result.label)", file: file, line: line)
    }
}
