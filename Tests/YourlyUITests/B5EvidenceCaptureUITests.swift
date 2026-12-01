import XCTest

/// Phase B5 screenshot evidence: the iPhone Calendar, the editor title, the writing toolbar's
/// selected state and the sheet headers, reached by real taps on synthetic data. **Not a test of
/// behaviour** — it asserts only that each state was reached, and is skipped unless
/// `B5_CAPTURE_DIR` is set (pass `TEST_RUNNER_B5_CAPTURE_DIR` to `xcodebuild`). The prefix
/// (`B5_CAPTURE_PREFIX`) and largest-text switch (`B5_CAPTURE_AX=1`) are set the same way.
/// Appearance is the simulator's (`simctl ui … appearance`).
///
/// The clock is pinned (`-pinnedNow`) so every run draws the same month.
final class B5EvidenceCaptureUITests: XCTestCase {
    private var directory: URL!
    private var prefix = ""
    private var largestText = false

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["B5_CAPTURE_DIR"], !dir.isEmpty else {
            throw XCTSkip("B5 evidence capture runs only when B5_CAPTURE_DIR is set")
        }
        directory = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        prefix = env["B5_CAPTURE_PREFIX"] ?? "shot"
        largestText = env["B5_CAPTURE_AX"] == "1"
        continueAfterFailure = true
    }

    // MARK: Helpers

    private func launch(_ extra: [String], now: String = "2026-11-18T09:41:00") -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-hasCompletedWelcome", "YES", "-resetStore", "-iCloudSyncEnabled", "NO",
                    "-appTheme", "system", "-appLockEnabled", "NO", "-pinnedNow", now]
        if largestText {
            args += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchArguments = args + extra
        app.launch()
        return app
    }

    private func shot(_ name: String, settle: TimeInterval = 0.8) {
        Thread.sleep(forTimeInterval: settle)
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: directory.appendingPathComponent("\(prefix)-\(name).png"))
    }

    /// The title is a text field before B5 and a text view after; both carry the `Title` identifier.
    private func title(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "Title").firstMatch
    }

    private func openCalendar(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Next month"].waitForExistence(timeout: 15), "calendar did not open")
    }

    // MARK: Calendar

    func testCalendarMonthSelectionAndTransition() {
        let app = launch(["-seedLibraryCalendar", "-openCalendar"])
        openCalendar(app)
        shot("cal-month", settle: 1.2)
        let day = app.buttons["day-2026-11-10"]
        if day.waitForExistence(timeout: 3) {
            if !day.isHittable { app.swipeUp() }
            day.tap()
            shot("cal-selected")
        }
        app.swipeUp()
        shot("cal-daylist")
        app.swipeDown(); app.swipeDown()
        app.buttons["Next month"].tap()
        shot("cal-next-month")
        app.buttons["Previous month"].tap()
        app.buttons["Previous month"].tap()
        shot("cal-previous-month")
    }

    func testCalendarLongMonthName() {
        let app = launch(["-seedLibraryCalendar", "-openCalendar"], now: "2026-09-15T09:41:00")
        openCalendar(app)
        shot("cal-september", settle: 1.2)
    }

    func testCalendarLocalizedMonth() {
        let app = launch(["-seedLibraryCalendar", "-openCalendar", "-AppleLocale", "te_IN"],
                         now: "2026-09-15T09:41:00")
        openCalendar(app)
        shot("cal-telugu", settle: 1.2)
        app.terminate()
        let hindi = launch(["-seedLibraryCalendar", "-openCalendar", "-AppleLocale", "hi_IN"],
                           now: "2026-09-15T09:41:00")
        openCalendar(hindi)
        shot("cal-hindi", settle: 1.2)
    }

    // MARK: Editor

    func testEditorShortTitle() {
        let app = launch(["-seedStructuredDemo", "-openSeededNote"])
        XCTAssertTrue(title(app).waitForExistence(timeout: 15))
        shot("editor-short", settle: 1.2)
    }

    func testEditorLongTitleWithKeyboardAndReturn() {
        let app = launch(["-seedStructuredDemo", "-openSeededNote"])
        let field = title(app)
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        // Past the end of the words, so the caret lands at the end of the title.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.85)).tap()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        field.typeText(" from the long winter drive through the park")
        shot("editor-long-title-keyboard", settle: 1.0)
        // Return on the title hands the caret to the body.
        app.typeText("\n")
        shot("editor-long-title-return", settle: 1.0)
        app.swipeDown()
        if app.keyboards.firstMatch.exists, app.buttons["Done"].exists { app.buttons["Done"].tap() }
        shot("editor-long-title-reading", settle: 1.0)
    }

    func testToolbarSelectedStyle() {
        let app = launch(["-seedStructuredDemo", "-openSeededNote", "-caretAtStart"])
        let style = app.buttons["Style"]
        if !style.waitForExistence(timeout: 8) {
            app.textViews.firstMatch.tap()
        }
        XCTAssertTrue(style.waitForExistence(timeout: 8), "the writing toolbar did not appear")
        shot("toolbar-heading", settle: 1.0)
        let bullet = app.buttons["Bulleted List"].exists ? app.buttons["Bulleted List"]
                                                          : app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bullet'")).firstMatch
        if bullet.waitForExistence(timeout: 3) {
            bullet.tap()
            shot("toolbar-bullet", settle: 1.0)
        }
    }

    // MARK: Sheets

    func testNewFolderSheetHeader() {
        let app = launch(["-seedLibraryHome", "-openNewFolder"])
        XCTAssertTrue(app.textFields["new-folder-name"].waitForExistence(timeout: 15))
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        shot("sheet-new-folder", settle: 1.2)
    }

    func testMoveSheetHeader() {
        let app = launch(["-seedSampleNotes"])
        let note = app.staticTexts["Random thoughts at night"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        note.press(forDuration: 1)
        let move = app.buttons["Move to Folder…"]
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        move.tap()
        XCTAssertTrue(app.staticTexts["Move to Folder"].waitForExistence(timeout: 5))
        shot("sheet-move", settle: 1.2)
    }
}
