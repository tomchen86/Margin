import XCTest

/// Waits that look at once. XCUITest's own look for the first time a second after they are asked, also where the element
/// is there already or gone already, which took a UI test run several minutes.
///
/// So these can answer about the screen as it was before a tap, where XCUITest's own mostly met the one after it. After a
/// tap or a new page, wait for something only the new screen has, or first for something of the old one to go:
///
/// - The reader's toolbar (its title, `Go Back`, `Contents`, and what `More` offers) changes once a page has loaded, a
///   moment after its text shows. Its title says that it has.
/// - The document browser, the folder picker and the share sheet run in processes of their own, whose animations XCUITest
///   doesn't wait for before a tap, as it does for Margin's.
/// - So does the Home Screen, whose zoom back into an app takes every tap: ``XCUIApplication/comeBack(file:line:)``.
extension XCUIElement {
    /// Whether it is there now, or within `timeout` seconds.
    func appears(within timeout: TimeInterval) -> Bool {
        exists || waitForExistence(timeout: timeout)
    }

    /// Whether it is gone now, or within `timeout` seconds.
    func disappears(within timeout: TimeInterval) -> Bool {
        !exists || waitForNonExistence(timeout: timeout)
    }

    /// Whether it is gone, or goes within the second one of the screen before can still take, and then stays away for
    /// `seconds`.
    func staysAway(for seconds: TimeInterval) -> Bool {
        disappears(within: 1) && !appears(within: seconds)
    }
}

extension XCUIApplication {
    /// Brings the app back to the front, and returns once iOS's zoom from the Home Screen is over, which takes every tap:
    /// the Home Screen has an icon, the app's own, until then.
    func comeBack(file: StaticString = #filePath, line: UInt = #line) {
        activate()
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(
            home.icons.firstMatch.disappears(within: 10), "the app is back from the Home Screen", file: file,
            line: line)
    }
}
