import XCTest

/// Home's chrome must not survive into a pushed editor.
///
/// Regression cover for a broken navigation handoff (2026-08-19): tapping New note pushed an editor
/// that rendered `model == nil` for its first frames — no date, no title, no toolbar — while Home's
/// `Search notes` field stayed anchored to the bottom of the screen and Home's profile / calendar /
/// compose controls floated over the editor's content, all of it disappearing a moment later. Two
/// ownership problems: the editor was not ready before the route activated, and Home's chrome was
/// declared on the same view as the stack's destinations.
final class NavigationHandoffUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func assertHomeChromeIsGone(_ app: XCUIApplication, _ context: String) {
        // Editor content is present…
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 10),
                      "[\(context)] editor body missing")
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 10),
                      "[\(context)] editor toolbar missing")
        // …and none of Home's chrome is.
        XCTAssertFalse(app.searchFields.firstMatch.exists,
                       "[\(context)] Home's search field is still in the editor")
        XCTAssertFalse(app.buttons["Search notes"].exists,
                       "[\(context)] Home's search control is still in the editor")
        for label in ["New note", "Calendar", "Profile"] {
            XCTAssertFalse(app.buttons[label].exists,
                           "[\(context)] Home's '\(label)' control is still in the editor")
        }
    }

    private func launched(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-hasCompletedWelcome", "YES",
                               "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO"] + extra
        app.launch()
        return app
    }

    func testComposeFromAnEmptyHomeHandsOverCleanly() {
        let app = launched()
        let compose = app.buttons["New note"]
        XCTAssertTrue(compose.waitForExistence(timeout: 15), "Home did not appear")
        compose.tap()
        assertHomeChromeIsGone(app, "empty Home")
    }

    func testComposeFromAPopulatedHomeHandsOverCleanly() {
        let app = launched(["-seedSampleNotes"])
        let compose = app.buttons["New note"]
        XCTAssertTrue(compose.waitForExistence(timeout: 15), "Home did not appear")
        compose.tap()
        assertHomeChromeIsGone(app, "populated Home")
    }

    func testOpeningAnExistingNoteHandsOverCleanly() {
        let app = launched(["-seedSampleNotes"])
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 15), "Home did not appear")
        let row = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Random thoughts at night")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "seeded note row missing")
        row.tap()
        assertHomeChromeIsGone(app, "existing note")
    }

    /// Back to Home restores Home's chrome, and composing again is still clean.
    func testBackThenComposeAgainHandsOverCleanly() {
        let app = launched(["-seedSampleNotes"])
        let compose = app.buttons["New note"]
        XCTAssertTrue(compose.waitForExistence(timeout: 15), "Home did not appear")
        compose.tap()
        assertHomeChromeIsGone(app, "first compose")

        app.buttons["Back to notes"].tap()
        XCTAssertTrue(compose.waitForExistence(timeout: 10), "Home chrome did not come back")
        // M2.1: Search lives in the header (button and/or custom field), not a bottom pill.
        let searchReturned = app.buttons["Search notes"].waitForExistence(timeout: 5)
            || app.searchFields.firstMatch.waitForExistence(timeout: 2)
        XCTAssertTrue(searchReturned, "Home's search control did not come back")

        // Re-resolve compose after Home rebuilds its toolbar.
        let composeAgain = app.buttons["New note"]
        XCTAssertTrue(composeAgain.waitForExistence(timeout: 8), "Compose control missing after return")
        composeAgain.tap()
        assertHomeChromeIsGone(app, "second compose")
    }
}

/// AT-001 exercises the actual folder → editor → Back and scene lifecycle paths.
final class UnchangedNoteNavigationUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testReadingKeepsTimestampAndFolderOrderAcrossBackBackgroundAndRelaunch() {
        let app = XCUIApplication()
        let base = ["-hasCompletedWelcome", "YES", "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO"]
        app.launchArguments = base + ["-resetStore", "-seedSampleNotes"]
        app.launch()

        func openFolder() {
            let folder = app.staticTexts["Learning"]
            XCTAssertTrue(folder.waitForExistence(timeout: 15))
            folder.tap()
            XCTAssertTrue(app.staticTexts["Alaska trip idea"].waitForExistence(timeout: 10))
        }
        func assertOrder() {
            let newer = app.staticTexts["SwiftData migration notes"]
            let older = app.staticTexts["Alaska trip idea"]
            XCTAssertTrue(newer.waitForExistence(timeout: 10))
            XCTAssertTrue(older.waitForExistence(timeout: 10))
            XCTAssertLessThan(newer.frame.minY, older.frame.minY,
                              "Reading the older note must not promote it in updatedAt order")
        }
        func openOlder() -> String {
            app.staticTexts["Alaska trip idea"].tap()
            XCTAssertTrue(app.buttons["Back to Learning"].waitForExistence(timeout: 10))
            let date = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Last edited ")).firstMatch
            XCTAssertTrue(date.waitForExistence(timeout: 10))
            return date.label
        }

        openFolder()
        assertOrder()
        let originalDate = openOlder()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["Back to Learning"].waitForExistence(timeout: 10))
        app.buttons["Back to Learning"].tap()
        assertOrder()
        XCTAssertEqual(openOlder(), originalDate)
        app.buttons["Back to Learning"].tap()
        app.terminate()

        app.launchArguments = base // reopen the same disk store; do not seed/reset again
        app.launch()
        openFolder()
        assertOrder()
        XCTAssertEqual(openOlder(), originalDate)
        app.buttons["Back to Learning"].tap()
        app.terminate()
    }
}

extension UnchangedNoteNavigationUITests {
    func testReadingStandaloneNoteKeepsTimestampAndOrderAcrossBackBackgroundAndRelaunch() {
        let app = XCUIApplication()
        let base = ["-hasCompletedWelcome", "YES", "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO"]
        app.launchArguments = base + ["-resetStore", "-seedSampleNotes"]
        app.launch()
        func assertOrder() {
            let newer = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "I don't know why")).firstMatch
            let older = app.staticTexts["Random thoughts at night"]
            XCTAssertTrue(newer.waitForExistence(timeout: 15))
            XCTAssertTrue(older.waitForExistence(timeout: 10))
            XCTAssertLessThan(newer.frame.minY, older.frame.minY)
        }
        func openOlder() -> String {
            app.staticTexts["Random thoughts at night"].tap()
            XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 10))
            let date = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Last edited ")).firstMatch
            XCTAssertTrue(date.waitForExistence(timeout: 10))
            return date.label
        }
        assertOrder()
        let before = openOlder()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 10))
        app.buttons["Back to notes"].tap()
        assertOrder()
        XCTAssertEqual(openOlder(), before)
        app.buttons["Back to notes"].tap()
        app.terminate()
        app.launchArguments = base
        app.launch()
        assertOrder()
        XCTAssertEqual(openOlder(), before)
        app.buttons["Back to notes"].tap()
        app.terminate()
    }
}

final class FolderNavigationUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testMinimalFolderCanBeEnteredRepeatedlyAndANewFolderStartsANote() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedMinimalFolder", "-hasCompletedWelcome", "YES",
                               "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO"]
        app.launch()
        for _ in 0..<3 {
            let folder = app.staticTexts["Learning"]
            XCTAssertTrue(folder.waitForExistence(timeout: 10))
            folder.tap()
            let note = app.staticTexts["Minimal folder note"]
            XCTAssertTrue(note.waitForExistence(timeout: 10))
            note.tap()
            XCTAssertTrue(app.buttons["Back to Learning"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.textViews.firstMatch.exists)
            app.buttons["Back to Learning"].tap()
            XCTAssertTrue(note.waitForExistence(timeout: 10))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["New Folder"].waitForExistence(timeout: 10))
        }
        app.buttons["New Folder"].tap()
        let name = app.textFields["new-folder-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.typeText("Trips")
        app.buttons["Create folder"].tap()
        XCTAssertTrue(app.buttons["Back to Trips"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textViews.firstMatch.exists)
        app.textViews.firstMatch.typeText("Synthetic trip note")
        app.buttons["Back to Trips"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic trip note"].waitForExistence(timeout: 10))
    }
}
