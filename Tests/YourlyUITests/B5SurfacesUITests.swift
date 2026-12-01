import XCTest

/// Phase B5 behaviour: the Calendar at the largest text size (AT-016), the wrapping note title and its
/// Return key, the writing toolbar's selected state, and the sheet headers' rendered targets.
/// Synthetic data only; the clock is pinned so every run draws November 2026.
final class B5SurfacesUITests: XCTestCase {
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String], largest: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-iCloudSyncEnabled", "NO",
                               "-appLockEnabled", "NO", "-appTheme", "system",
                               "-pinnedNow", "2026-11-18T09:41:00"]
            + (largest ? Self.largest : []) + extra
        app.launch()
        return app
    }

    private func assertTarget(_ e: XCUIElement, _ name: String, min: CGFloat = 44,
                              file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(e.frame.width, min, "\(name) \(e.frame)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(e.frame.height, min, "\(name) \(e.frame)", file: file, line: line)
    }

    // MARK: Calendar

    /// AT-016: at the largest text size the month title has a line to itself, clear of both arrows,
    /// and every day of the month is a full target inside the screen.
    func testCalendarAtTheLargestTextKeepsTheMonthAndEveryDayReadable() {
        let app = launch(["-seedLibraryCalendar", "-openCalendar"], largest: true)
        let next = app.buttons["Next month"], previous = app.buttons["Previous month"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        let title = app.staticTexts["November 2026"]
        XCTAssertTrue(title.exists, "the month title is not one whole label")
        let screen = app.windows.firstMatch.frame
        print("B5 month title \(title.frame) previous \(previous.frame) next \(next.frame)")
        XCTAssertFalse(title.frame.intersects(next.frame), "the title runs into Next month")
        XCTAssertFalse(title.frame.intersects(previous.frame), "the title runs into Previous month")
        XCTAssertLessThanOrEqual(title.frame.maxX, screen.maxX)
        assertTarget(next, "Next month"); assertTarget(previous, "Previous month")

        for day in 1...30 {
            let id = String(format: "day-2026-11-%02d", day)
            let cell = app.buttons[id]
            for _ in 0..<4 where cell.exists && !cell.isHittable { app.swipeUp() }
            XCTAssertTrue(cell.exists, "\(id) missing")
            XCTAssertGreaterThanOrEqual(cell.frame.width, 44, "\(id) \(cell.frame)")
            XCTAssertGreaterThanOrEqual(cell.frame.minX, screen.minX, id)
            XCTAssertLessThanOrEqual(cell.frame.maxX, screen.maxX + 0.5, id)
        }
    }

    /// Month navigation and day selection still work at the largest size, and the selected day says so.
    func testCalendarNavigationAndSelectionAtTheLargestText() {
        let app = launch(["-seedLibraryCalendar", "-openCalendar"], largest: true)
        XCTAssertTrue(app.buttons["Next month"].waitForExistence(timeout: 15))
        app.buttons["Next month"].tap()
        XCTAssertTrue(app.staticTexts["December 2026"].waitForExistence(timeout: 5))
        app.buttons["Previous month"].tap()
        XCTAssertTrue(app.staticTexts["November 2026"].waitForExistence(timeout: 5))
        let day = app.buttons["day-2026-11-10"]
        for _ in 0..<4 where !day.isHittable { app.swipeUp() }
        day.tap()
        XCTAssertTrue(day.isSelected, "the tapped day is not marked selected")
        XCTAssertFalse(app.buttons["day-2026-11-18"].isSelected)
    }

    // MARK: Title

    private func openSeededNote(_ app: XCUIApplication) -> XCUIElement {
        let title = app.textViews["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 15), "the editor did not open")
        return title
    }

    private static let tail = " from the long winter drive through the park"

    /// A long title wraps at full size; Return adds nothing to it and moves on to the body, whose
    /// writing toolbar appears below the title, never over it.
    func testALongTitleWrapsAndReturnMovesToTheBody() {
        let app = launch(["-seedStructuredDemo", "-openSeededNote"])
        let title = openSeededNote(app)
        let oneLine = title.frame.height
        // Tapping past the end of the words puts the caret at the end, as it does in any text view.
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        title.typeText(Self.tail)
        let typed = title.value as? String ?? ""
        XCTAssertEqual(typed, "Yellowstone notes" + Self.tail, "the words did not land where the caret was")
        XCTAssertTrue(typed.hasSuffix(Self.tail.trimmingCharacters(in: .whitespaces)), typed)
        XCTAssertGreaterThan(title.frame.height, oneLine * 1.8, "the title did not wrap: \(title.frame)")
        XCTAssertFalse(app.buttons["Style"].exists, "the toolbar shows while the title is edited")

        app.typeText("\n")
        XCTAssertTrue(app.buttons["Style"].waitForExistence(timeout: 5), "Return did not move to the body")
        let after = title.value as? String ?? ""
        XCTAssertEqual(after, typed, "Return changed the title")
        XCTAssertFalse(after.contains("\n"))
        // The caret went to the end of the note, so the page may have scrolled the title away; where
        // the title is still on screen, the toolbar must not overlap it.
        let style = app.buttons["Style"]
        if title.frame.maxY.isFinite {
            XCTAssertFalse(style.frame.intersects(title.frame), "the toolbar covers the title")
        }
    }

    /// At the largest size, the line being typed in a long title stays above the keyboard.
    func testALongTitleAtTheLargestTextStaysAboveTheKeyboard() {
        let app = launch(["-seedStructuredDemo", "-openSeededNote"], largest: true)
        let title = openSeededNote(app)
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        title.typeText(Self.tail + " and everything we packed")
        Thread.sleep(forTimeInterval: 0.5)
        print("B5 AX5 title \(title.frame) keyboard \(keyboard.frame)")
        XCTAssertLessThanOrEqual(title.frame.maxY, keyboard.frame.minY + 1,
                                 "the end of the title is under the keyboard")
        app.typeText("\n")
        XCTAssertTrue(app.buttons["Style"].waitForExistence(timeout: 5))
    }

    // MARK: Toolbar

    /// The selected style is spoken as selected, not only drawn.
    func testTheToolbarMarksTheSelectedStyle() {
        let app = launch(["-seedStructuredDemo", "-openSeededNote", "-caretAtStart"])
        let bullet = app.buttons["Bulleted List"]
        XCTAssertTrue(bullet.waitForExistence(timeout: 10))
        XCTAssertFalse(bullet.isSelected)
        bullet.tap()
        XCTAssertTrue(bullet.isSelected, "the applied style is not marked selected")
        XCTAssertFalse(app.buttons["Checklist"].isSelected)
    }

    // MARK: Sheet headers

    /// Designed at 48 points, the header actions measure at least 44 inside a medium-detent sheet.
    func testNewFolderHeaderTargetsAreAtLeast44Rendered() {
        let app = launch(["-seedLibraryHome", "-openNewFolder"])
        XCTAssertTrue(app.textFields["new-folder-name"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1)
        let cancel = app.buttons["Cancel"]
        print("B5 New Folder Cancel \(cancel.frame)")
        assertTarget(cancel, "Cancel")
        app.textFields["new-folder-name"].typeText("Trips")
        let create = app.buttons["Create folder"]
        print("B5 New Folder Create \(create.frame)")
        assertTarget(create, "Create folder")
        create.tap()
        // Creating opens the new folder, exactly as before the header change.
        XCTAssertTrue(app.buttons["Back to Trips"].waitForExistence(timeout: 10), "the new folder did not open")
    }

    func testMoveHeaderTargetIsAtLeast44Rendered() {
        let app = launch(["-seedSampleNotes"])
        let note = app.staticTexts["Random thoughts at night"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        note.press(forDuration: 1)
        app.buttons["Move to Folder…"].tap()
        XCTAssertTrue(app.staticTexts["Move to Folder"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        let cancel = app.buttons["Cancel"]
        print("B5 Move Cancel \(cancel.frame)")
        assertTarget(cancel, "Cancel")
        cancel.tap()
        XCTAssertFalse(app.staticTexts["Move to Folder"].waitForExistence(timeout: 2), "Cancel did not close")
    }
}
