import XCTest

/// The system find bar, opened with ⌘F.
extension DocumentBrowser {
    /// Presses ⌘F until the system find bar opens, waiting 1.5 s for it after each press, up to 10
    /// presses, and returns its search field.
    ///
    /// A ⌘F that XCUITest presses can be lost, and it is no fault of Margin's (#72): UIKit registers
    /// an app's ⌘ shortcuts with the system only while a hardware keyboard is attached, and XCUITest
    /// attaches its keyboard for each key it presses and detaches it right after. A ⌘F that arrives
    /// before Margin has registered goes to the system and is dropped, and that press is what makes
    /// Margin register, so the next one usually opens the bar. No wait can stand in for the press. A
    /// real keyboard stays attached. Code where ⌘F never works still fails.
    ///
    /// Press Escape before tapping the page. In six runs on one simulator, the bar opened by the 5th
    /// press with Escape first, and only by the 9th without it.
    func openFindBarWithCommandF(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let field = app.searchFields["find.searchField"].firstMatch
        for _ in 1...10 {
            app.typeKey("f", modifierFlags: .command)
            if field.waitForExistence(timeout: 1.5) { return field }
        }
        XCTFail("⌘F opens the system find bar, pressed 10 times", file: file, line: line)
        return field
    }
}
