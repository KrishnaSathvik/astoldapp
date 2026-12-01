import XCTest

/// A3 — quitting keeps the last words, and a normal launch shows a window (LA-004, LA-005; 2026-11-12).
///
/// The library is a throwaway file in the app's own temporary folder (`-inMemoryStore -testStoreName`),
/// so the owner's notes are never opened. Nothing here records or sends audio.
final class MacQuitAndLaunchUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func app(store: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-inMemoryStore", "-testStoreName", store, "-ApplePersistenceIgnoreState", "YES"]
        return app
    }

    private func waitForWindow(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.waitForExistence(timeout: 10)
    }

    /// Typed, then quit at once — well inside the 400 ms autosave delay.
    func testQuittingRightAfterTypingKeepsTheWords() {
        let store = "quit-\(UUID().uuidString)"
        let words = "typed just before quitting \(Int.random(in: 1000...9999))"

        let first = app(store: store)
        first.launch()
        first.activate()
        XCTAssertTrue(waitForWindow(first), "the library window never appeared")
        XCTAssertTrue(first.buttons["New Note"].waitForExistence(timeout: 5))
        first.buttons["New Note"].click()
        let editor = first.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.click()
        editor.typeText(words)
        first.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(first.wait(for: .notRunning, timeout: 10), "the app did not quit")

        let second = app(store: store)
        second.launch()
        second.activate()
        XCTAssertTrue(waitForWindow(second), "the relaunched app showed no window")
        let kept = second.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)).firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 10), "the words typed before quitting were lost")
        second.terminate()
    }
}
