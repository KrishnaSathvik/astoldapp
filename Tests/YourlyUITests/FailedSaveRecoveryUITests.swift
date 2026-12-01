import XCTest

/// AT-006 / A2 — words a save could not land survive the app being killed, and come back only as the
/// user chooses (2026-11-11).
///
/// The first launch empties the library (`-resetStore`) and makes every editor save fail
/// (`-failEditorSavesForTests`, DEBUG only and only on a library a test just emptied). `terminate()`
/// then ends the process with the words held only in memory — before AT-006, that was the loss.
final class FailedSaveRecoveryUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private static let offerTitle = "Some writing wasn't saved"
    private static let words = "words the store refused"

    private func typeWhileSavesFailThenKill() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-failEditorSavesForTests", "-hasCompletedWelcome", "YES"]
        app.launch()
        let compose = app.buttons["New note"]
        XCTAssertTrue(compose.waitForExistence(timeout: 15), "Home did not appear")
        compose.tap()
        let field = app.textViews.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15), "editor body did not appear")
        field.tap()
        field.typeText(Self.words)
        sleep(2)                                    // past the autosave, which fails
        app.terminate()
    }

    private func relaunch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES"]
        app.launch()
        return app
    }

    /// A library row holding the words — not the alert, whose message quotes them.
    private func row(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "library-note-"))
            .containing(NSPredicate(format: "label CONTAINS %@", Self.words)).firstMatch
    }

    func testWritingThatCouldNotSaveIsRecoveredAsANewNote() {
        typeWhileSavesFailThenKill()
        let app = relaunch()

        let offer = app.alerts[Self.offerTitle]
        XCTAssertTrue(offer.waitForExistence(timeout: 15), "the unsaved writing was not offered back")
        XCTAssertFalse(row(app).exists, "a note appeared before anybody chose to recover it")
        offer.buttons["Recover as New Note"].tap()

        XCTAssertTrue(row(app).waitForExistence(timeout: 10), "the recovered words are not in the library")

        // Recovered once means recovered: the next launch offers nothing, and there is one copy.
        app.terminate()
        let again = relaunch()
        XCTAssertTrue(row(again).waitForExistence(timeout: 15))
        XCTAssertFalse(again.alerts[Self.offerTitle].waitForExistence(timeout: 3), "it was offered twice")
    }

    func testDiscardingMeansItIsGone() {
        typeWhileSavesFailThenKill()
        let app = relaunch()
        let offer = app.alerts[Self.offerTitle]
        XCTAssertTrue(offer.waitForExistence(timeout: 15))
        offer.buttons["Discard"].tap()
        XCTAssertFalse(row(app).waitForExistence(timeout: 3))

        app.terminate()
        let again = relaunch()
        XCTAssertTrue(again.buttons["New note"].waitForExistence(timeout: 15))
        XCTAssertFalse(again.alerts[Self.offerTitle].waitForExistence(timeout: 3), "a discarded draft came back")
    }

    func testNotNowKeepsItForTheNextLaunch() {
        typeWhileSavesFailThenKill()
        let app = relaunch()
        let offer = app.alerts[Self.offerTitle]
        XCTAssertTrue(offer.waitForExistence(timeout: 15))
        offer.buttons["Not Now"].tap()

        app.terminate()
        let again = relaunch()
        let next = again.alerts[Self.offerTitle]
        XCTAssertTrue(next.waitForExistence(timeout: 15), "Not Now lost the writing")
        next.buttons["Discard"].tap()
    }
}
