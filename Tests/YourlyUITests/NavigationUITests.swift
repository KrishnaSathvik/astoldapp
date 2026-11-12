import XCTest

/// Verifies the tap-driven navigation that screenshots can't: compose → editor → back → Home,
/// Calendar / Profile / Theme push and pop. Each interaction waits for its target to be hittable
/// first, so the flow is resilient to launch/animation timing.
final class NavigationUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchedApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-seedSampleNotes",
                               "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO"]
        app.launch()
        // Home is ready when the New note button exists.
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 15), "Home did not appear")
        return app
    }

    @discardableResult
    private func tap(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 8) -> Bool {
        guard element.waitForExistence(timeout: timeout) else {
            XCTFail("missing element: \(message)")
            return false
        }
        element.tap()
        return true
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// LA-002. The simulator has no Face ID, which is the state that used to turn an existing lock into
    /// first-time setup. It must show the lock, offer no way to set up or cancel, and build no library.
    func testAnEnabledLockWithoutBiometricsStaysLockedAndHidesTheLibrary() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-seedSampleNotes",
                               "-iCloudSyncEnabled", "NO", "-appLockEnabled", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["lock-unlock"].waitForExistence(timeout: 15), "lock screen did not appear")
        XCTAssertFalse(app.buttons["lock-code-cancel"].exists, "a protected library offered Cancel")
        XCTAssertFalse(app.buttons["1"].exists, "a protected library offered code setup")
        assertLibraryIsNotInTheTree(app)
    }

    private func assertLibraryIsNotInTheTree(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(app.buttons["New note"].exists, "library controls are in the tree", file: file, line: line)
        XCTAssertFalse(app.descendants(matching: .any)["library-list"].exists, "the library is in the tree", file: file, line: line)
        XCTAssertFalse(app.staticTexts["Random thoughts at night"].exists, "note text is in the tree", file: file, line: line)
    }

    private func launchedCodeLock() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-seedSampleNotes",
                               "-iCloudSyncEnabled", "NO", "-debugLockCode", "123456"]
        app.launch()
        return app
    }

    private func enterCode(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 15), "code entry did not appear", file: file, line: line)
        for digit in "123456" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(app.buttons["1"].waitForNonExistence(timeout: 8), "the code did not unlock", file: file, line: line)
    }

    private func leaveAndReturn(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "the app did not go to the background")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the app did not return")
    }

    func testRelockingRemovesTheLibraryAndUnlockingRestoresIt() {
        let app = launchedCodeLock()
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 15))
        assertLibraryIsNotInTheTree(app)
        enterCode(app)
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8), "Home did not appear")
        leaveAndReturn(app)
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 10), "the app did not relock")
        assertLibraryIsNotInTheTree(app)
        enterCode(app)
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8), "Home was not restored")
    }

    func testAFullScreenCoverIsNotExposedByTheLockAndComesBack() {
        let app = launchedCodeLock()
        enterCode(app)
        tap(app.buttons["library-new-project"], "New Folder")
        XCTAssertTrue(app.textFields["new-folder-name"].waitForExistence(timeout: 8), "New Folder did not open")
        leaveAndReturn(app)
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 10), "the lock is not in front of the cover")
        XCTAssertFalse(app.textFields["new-folder-name"].exists, "the cover is exposed while locked")
        enterCode(app)
        XCTAssertTrue(app.textFields["new-folder-name"].waitForExistence(timeout: 8), "the cover was not restored")
    }

    func testAnOpenNoteIsHiddenTakesNoKeyboardWhileLockedAndIsRestored() {
        let app = launchedCodeLock()
        enterCode(app)
        tap(app.buttons["New note"], "New note")
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8), "the editor did not open")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "a new note should have the keyboard")
        app.typeText("Private words")
        leaveAndReturn(app)
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 10), "the app did not relock")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the keyboard is still up behind the lock")
        XCTAssertFalse(app.buttons["Back to notes"].exists, "the editor is in the tree while locked")
        XCTAssertFalse(app.textViews.firstMatch.exists, "the note text is in the tree while locked")
        enterCode(app)
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8), "the open note was not restored")
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(app.textViews.firstMatch.value as? String, "Private words", "the note changed across the lock")
    }

    func testComposeThenBackReturnsHome() {
        let app = launchedApp()
        tap(app.buttons["New note"], "New note")
        tap(app.buttons["Back to notes"], "editor back button")
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8), "Should return to Home")
        XCTAssertFalse(app.buttons["Back to notes"].exists, "Editor should be gone")
    }

    /// The Back button on a *brand-new* note is the chevron alone.
    ///
    /// Asserted on the rendered navigation bar, not on `EditorOrigin`: the enum's own unit tests pass
    /// happily while the button says "Notes", because what reaches the button is a separate question
    /// from what the enum returns. This test is the one that fails when the origin goes stale on its
    /// way through `navigationDestination`.
    func testANewNotesBackButtonIsTheChevronAlone() {
        let app = launchedApp()
        tap(app.buttons["New note"], "New note")
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8), "editor should open")
        let back = app.navigationBars.element(boundBy: 0).buttons.element(boundBy: 0)
        XCTAssertEqual(back.staticTexts.count, 0,
                       "A new note's Back button must carry no word beside the chevron")
    }

    /// The same for an *existing* note (changed 2026-08-26 — this previously asserted "Notes").
    /// The word is gone from every origin, so the one thing left to check is that no origin
    /// reintroduces it.
    func testAnExistingNotesBackButtonIsAlsoTheChevronAlone() {
        let app = launchedApp()
        let note = app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Random thoughts at night"))
            .firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8), "seeded note should exist")
        note.tap()
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8), "editor should open")
        let back = app.navigationBars.element(boundBy: 0).buttons.element(boundBy: 0)
        XCTAssertEqual(back.staticTexts.count, 0,
                       "An existing note's Back button must carry no word either")
        XCTAssertEqual(back.label, "Back to notes",
                       "the spoken destination is all that survives the word being dropped")
    }

    /// A new note is a capture intent: the editor opens with the keyboard already up.
    func testNewNoteOpensWithTheKeyboard() {
        let app = launchedApp()
        tap(app.buttons["New note"], "New note")
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 8),
                      "A new note should open ready to type")
    }

    /// An existing note is a reading intent: nothing takes first responder, so no keyboard.
    func testExistingNoteOpensForReadingWithoutTheKeyboard() {
        let app = launchedApp()
        let note = app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Random thoughts at night"))
            .firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8), "seeded note should exist")
        note.tap()
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8), "Editor should open")
        XCTAssertFalse(app.keyboards.element.waitForExistence(timeout: 3),
                       "Opening an existing note must not raise the keyboard")
        // Autosave is the only save and the editor carries no completion control at all (RULES.md §4).
        XCTAssertFalse(app.buttons["Dismiss keyboard"].exists, "the editor must not offer Done")
        XCTAssertFalse(app.buttons["More actions"].exists, "the editor must not offer an overflow menu")
    }

    /// Tapping the body starts editing. There is no Done: the keyboard leaves by scrolling the body
    /// or by navigating Back, and autosave means neither is a save (RULES.md §4).
    func testTappingBodyStartsEditingAndOffersNoDoneButton() {
        let app = launchedApp()
        let note = app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Random thoughts at night"))
            .firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8))
        note.tap()
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8))

        app.textViews.firstMatch.tap()
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 8),
                      "Tapping the body should start editing")

        XCTAssertFalse(app.buttons["Dismiss keyboard"].exists,
                       "the editor must not offer a Done button while writing")
        // Back is the exit, and it saves. Nothing has to be pressed first.
        XCTAssertTrue(app.buttons["Back to notes"].exists)
    }

    func testSwipeToDeleteRemovesNote() {
        let app = launchedApp()
        let note = app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Random thoughts at night"))
            .firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8), "seeded note should exist")
        note.swipeLeft()
        tap(app.buttons["Delete"], "revealed Delete button")
        XCTAssertTrue(note.waitForNonExistence(timeout: 8), "note should be removed after delete")
    }

    func testCalendarPagePushesAndPops() {
        let app = launchedApp()
        tap(app.buttons["Calendar"], "calendar button")
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 8), "Calendar should push")
        back(app)
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8), "Should return to library")
    }

    func testSettingsPagePushesAndPops() {
        let app = launchedApp()
        tap(app.buttons["Profile"], "profile button")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8), "Settings should push")
        back(app)
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8), "Should return to library")
    }

    func testSettingsAboutAndPrivacyPushAndPop() {
        let app = launchedApp()
        tap(app.buttons["Profile"], "profile button")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8))

        tap(app.buttons["What is As Told"], "What is As Told row")
        XCTAssertTrue(app.navigationBars["What is As Told"].waitForExistence(timeout: 8), "About should push")
        back(app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8), "Back to Settings")

        tap(app.buttons["Privacy"], "Privacy row")
        XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 8), "Privacy should push")

        // App Review 5.1.1(i) wants the policy reachable from inside the app, and the permanent
        // voice explanation has to be findable without waiting for the one-time disclosure.
        XCTAssertTrue(app.buttons["Privacy Policy"].waitForExistence(timeout: 8),
                      "Privacy should link out to the hosted policy")

        tap(app.buttons["Voice Transcription"], "Voice Transcription row")
        XCTAssertTrue(app.navigationBars["Voice Transcription"].waitForExistence(timeout: 8),
                      "Voice Transcription detail should push")
        back(app)
        XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 8), "Back to Privacy")
    }

    /// Apple's automated audit, scoped to the types we enforce: hit-region size + sufficient element
    /// descriptions. (Contrast/Dynamic-Type are logged separately — the muted "Quiet Editorial"
    /// palette is a reviewed design choice; see docs/03-design-system.md §14.)
    private static let enforcedAudits: XCUIAccessibilityAuditType = [.hitRegion, .sufficientElementDescription]

    @MainActor func testHomeAccessibilityAudit() throws {
        let app = launchedApp()
        try app.performAccessibilityAudit(for: Self.enforcedAudits)
    }

    /// The audit answers whether anything is too small. This answers what was measured, and whether
    /// neighbours took each other's taps.
    private func assertTouchTargets(_ controls: [XCUIElement], in app: XCUIApplication,
                                    file: StaticString = #filePath, line: UInt = #line) {
        let screen = app.windows.firstMatch.frame
        let frames = controls.map { control -> CGRect in
            XCTAssertTrue(control.waitForExistence(timeout: 8), "missing \(control)", file: file, line: line)
            return control.frame
        }
        print("touch-targets \(Int(screen.width))pt: " + frames.map { "\($0.width)x\($0.height)" }.joined(separator: " "))
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.lifetime = .keepAlways
        add(evidence)
        for (index, frame) in frames.enumerated() {
            XCTAssertGreaterThanOrEqual(frame.width, 44, "control \(index) width", file: file, line: line)
            XCTAssertGreaterThanOrEqual(frame.height, 44, "control \(index) height", file: file, line: line)
            XCTAssertTrue(screen.contains(frame), "control \(index) leaves the screen", file: file, line: line)
            for other in frames[(index + 1)...] {
                let overlap = frame.intersection(other)
                XCTAssertTrue(overlap.isNull || overlap.width < 0.5 || overlap.height < 0.5,
                              "control \(index) overlaps a neighbour by \(overlap)", file: file, line: line)
            }
        }
    }

    private func homeControls(_ app: XCUIApplication) -> [XCUIElement] {
        ["Profile", "Calendar", "New Folder", "New note", "New voice note"].map { app.buttons[$0] }
    }

    @MainActor func testHomeTouchTargets() {
        let app = launchedApp()
        assertTouchTargets(homeControls(app), in: app)
    }

    @MainActor func testHomeTouchTargetsAtTheLargestAccessibilityText() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-seedSampleNotes",
                               "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        assertTouchTargets(homeControls(app), in: app)
        tap(app.buttons["Calendar"], "calendar button")
        XCTAssertTrue(app.buttons["Next month"].waitForExistence(timeout: 8))
        assertTouchTargets([app.buttons["Previous month"], app.buttons["Next month"]], in: app)
    }

    @MainActor func testCalendarTouchTargetsAndAudit() throws {
        let app = launchedApp()
        tap(app.buttons["Calendar"], "calendar button")
        assertTouchTargets([app.buttons["Previous month"], app.buttons["Next month"]], in: app)
        try app.performAccessibilityAudit(for: .hitRegion)
    }

    private func launchedQuickVoice(_ fake: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore",
                               "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO", fake]
        app.launch()
        XCTAssertTrue(app.buttons["New voice note"].waitForExistence(timeout: 15))
        app.buttons["New voice note"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10), "the capture did not start")
        return app
    }

    @MainActor func testVoiceCapsuleTouchTargetsWhileRecordingAndPaused() throws {
        let app = launchedQuickVoice("-voiceFakeSuccess")
        assertTouchTargets([app.buttons["Pause"], app.buttons["Done"], app.buttons["Discard Recording"]], in: app)
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        assertTouchTargets([app.buttons["Resume"], app.buttons["Done"], app.buttons["Discard Recording"]], in: app)
        try app.performAccessibilityAudit(for: .hitRegion)
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "a tap must still reach Resume")
    }

    @MainActor func testVoiceFailureActionsTouchTargets() {
        let app = launchedQuickVoice("-voiceFakeFailure")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Retry"].waitForExistence(timeout: 10), "the failure did not appear")
        let actions = app.buttons.allElementsBoundByIndex.filter { ["Retry", "Delete Recording"].contains($0.label) }
        XCTAssertEqual(actions.count, 2)
        assertTouchTargets(actions, in: app)
    }

    @MainActor func testSettingsAccessibilityAudit() throws {
        let app = launchedApp()
        tap(app.buttons["Profile"], "profile button")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8))
        try app.performAccessibilityAudit(for: Self.enforcedAudits)
    }

    /// The editor in its reading state — the screen a user spends the most time looking at.
    @MainActor func testEditorAccessibilityAudit() throws {
        let app = launchedApp()
        let note = app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Random thoughts at night"))
            .firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8))
        note.tap()
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8))
        try app.performAccessibilityAudit(for: Self.enforcedAudits)
    }

    func testThemePickerOpensAndSelectsDark() {
        let app = launchedApp()
        tap(app.buttons["Profile"], "profile button")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8))

        tap(app.staticTexts["Theme"], "Theme row")
        XCTAssertTrue(app.navigationBars["Theme"].waitForExistence(timeout: 8), "Theme screen should push")

        tap(app.staticTexts["Dark"], "Dark option")
        back(app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8), "Back to Settings")
    }
}

/// What the editor does *not* show. The screen is Back, Style, and the note — no Done, no overflow,
/// no delete. Each of those was removed for a reason, and each would look like a harmless addition
/// to someone who did not know the reason, so their absence is asserted rather than assumed.
final class EditorChromeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchedApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-seedSampleNotes",
                               "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 15), "Home did not appear")
        return app
    }

    private func openSeededNote(_ app: XCUIApplication) {
        let note = app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Random thoughts at night"))
            .firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8), "seeded note should exist")
        note.tap()
        XCTAssertTrue(app.buttons["Back to notes"].waitForExistence(timeout: 8), "editor should open")
    }

    /// The editor carries no overflow menu. Deleting a note is done on the timeline, by swiping it —
    /// one place, one gesture. An overflow in here is how Export / Duplicate arrive (RULES.md §7), so
    /// its absence is the fence.
    ///
    /// **Share moved from forbidden to required** (2026-08-26). This test listed `Share` among the
    /// things that must not exist, which was true right up until §7 admitted per-note sharing and §4
    /// made Share part of the header: "Back, **the note's date**, **Share**, Style menu". The rule
    /// moved and the fence did not, so it was failing against correct code. Note what did *not* change:
    /// Share is one button, never the first item of an `…` menu, and everything the overflow would have
    /// carried is still forbidden below.
    func testTheEditorHasNoOverflowMenu() {
        let app = launchedApp()
        openSeededNote(app)

        XCTAssertTrue(app.buttons["Share"].exists,
                      "Share is a required header element (RULES.md §4)")
        XCTAssertFalse(app.buttons["More actions"].exists, "the editor must not offer an overflow menu")
        XCTAssertFalse(app.buttons["Delete Note"].exists, "delete belongs to the timeline, not the editor")
        for forbidden in ["Export", "Duplicate", "Word Count", "Pin"] {
            XCTAssertFalse(app.buttons[forbidden].exists, "\(forbidden) must not be in the editor")
        }
    }

    /// The only chrome the editor shows while writing: Back and Style. Everything else was either a
    /// save control the app does not need or an action that belongs somewhere else.
    func testEditorChromeIsBackAndStyleOnly() {
        let app = launchedApp()
        openSeededNote(app)
        app.textViews.firstMatch.tap()
        XCTAssertTrue(app.buttons["Style"].waitForExistence(timeout: 8), "Style should be available")

        XCTAssertFalse(app.buttons["Dismiss keyboard"].exists)
        XCTAssertFalse(app.buttons["More actions"].exists)
        XCTAssertTrue(app.buttons["Back to notes"].exists)
    }
}

/// The calendar reaches a day's notes in place: tap a day, its notes appear under the grid, tap one
/// to open it — and Back comes home to the calendar, not to Home.
final class CalendarDayNotesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchedApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-seedSampleNotes",
                               "-pinnedNow", "2026-11-15T12:00:00", "-iCloudSyncEnabled", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 15), "Home did not appear")
        return app
    }

    private func openCalendar(_ app: XCUIApplication) {
        app.buttons["Calendar"].tap()
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 8), "Calendar should push")
    }

    private static func dayIdentifier(daysAgo: Int) -> String {
        let cal = Calendar.current
        let today = cal.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12))!
        let date = cal.date(byAdding: .day, value: -daysAgo, to: today)!
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "day-%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private func note(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// The core of the change: a day's notes are listed on the calendar, not on another screen.
    func testTappingADayListsThatDaysNotesOnTheCalendar() {
        let app = launchedApp()
        openCalendar(app)

        // Two days ago the seed has "Work ideas"; yesterday it has "Random thoughts at night".
        app.buttons[Self.dayIdentifier(daysAgo: 2)].tap()
        XCTAssertTrue(note(app, "Work ideas").waitForExistence(timeout: 8),
                      "that day's note should be listed under the grid")
        XCTAssertFalse(note(app, "Random thoughts at night").exists,
                       "another day's note must not be listed")
        XCTAssertTrue(app.navigationBars["Calendar"].exists, "still on the calendar — no navigation")

        app.buttons[Self.dayIdentifier(daysAgo: 1)].tap()
        XCTAssertTrue(note(app, "Random thoughts at night").waitForExistence(timeout: 8),
                      "selecting another day swaps the list")
        XCTAssertFalse(note(app, "Work ideas").exists)
    }

    /// Opening a note from the calendar and coming back must land on the calendar, with the same
    /// day still selected — never on Home.
    func testOpeningANoteFromTheCalendarReturnsToTheCalendar() {
        let app = launchedApp()
        openCalendar(app)

        app.buttons[Self.dayIdentifier(daysAgo: 2)].tap()
        let row = note(app, "Work ideas")
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        row.tap()

        // Back must *announce* Calendar, not Notes. It always went to the calendar — it just named a
        // screen the tap does not lead to, which is a back button breaking its one promise (fixed
        // 2026-08-25). Since 2026-08-26 the naming is spoken only: the button draws a bare chevron
        // from here too, so this label is the entire difference the origin still makes.
        let back = app.buttons["Back to calendar"]
        XCTAssertTrue(back.waitForExistence(timeout: 8), "editor should open with a Back to calendar")
        XCTAssertFalse(app.buttons["Back to notes"].exists,
                       "a note opened from the calendar must not offer Back to notes")
        XCTAssertEqual(back.staticTexts.count, 0,
                       "the calendar's Back button carries no word either")
        back.tap()

        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 8),
                      "Back should return to the calendar, not Home")
        XCTAssertTrue(note(app, "Work ideas").waitForExistence(timeout: 8),
                      "the same day should still be selected")
        XCTAssertFalse(app.buttons["New note"].exists, "should not have fallen through to Home")
    }

    /// A day with nothing on it says so, in place.
    func testADayWithNoNotesSaysSoInPlace() {
        let app = launchedApp()
        openCalendar(app)

        app.buttons[Self.dayIdentifier(daysAgo: 4)].tap()   // the seed stops at 2 days ago
        XCTAssertTrue(app.staticTexts["Nothing written on this day."].waitForExistence(timeout: 8))
        XCTAssertTrue(app.navigationBars["Calendar"].exists, "still on the calendar")
    }

    /// A note opened from the calendar offers no delete either — the calendar is a way to reach a
    /// date, not a second place to manage notes (RULES.md §1). Back returns to the calendar.
    func testANoteOpenedFromTheCalendarOffersNoDeleteAndReturnsThere() {
        let app = launchedApp()
        openCalendar(app)

        app.buttons[Self.dayIdentifier(daysAgo: 2)].tap()
        let row = note(app, "Work ideas")
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        row.tap()

        XCTAssertTrue(app.buttons["Back to calendar"].waitForExistence(timeout: 8),
                      "the note should open, offering Back to calendar")
        XCTAssertFalse(app.buttons["More actions"].exists, "no overflow in the editor")
        XCTAssertFalse(app.buttons["Delete Note"].exists, "no delete in the editor")

        app.buttons["Back to calendar"].tap()
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 8),
                      "Back should return to the calendar")
        XCTAssertTrue(note(app, "Work ideas").waitForExistence(timeout: 8),
                      "the note is still there — nothing deleted it")
    }
}

/// Unified library identity (M2): Projects + Notes, with Calendar/Settings in the footer.
///
/// Period-based Home / Browse older notes / Show all N were retired for the unified product
/// (`RULES.md` §0a). `HomeLibrary` unit tests remain for the bucketing helpers until M3 removes them.
final class LibraryUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchedApp(seed: String? = "-seedSampleNotes") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore"]
        if let seed { app.launchArguments.append(seed) }
        app.launch()
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 15), "Library did not appear")
        return app
    }

    func testLibraryShowsProjectsAndNotesSections() {
        let app = launchedApp()
        XCTAssertTrue(app.staticTexts["FOLDERS"].waitForExistence(timeout: 8)
                      || app.staticTexts["Folders"].waitForExistence(timeout: 2),
                      "Folders section should be present")
        XCTAssertTrue(app.staticTexts["NOTES"].waitForExistence(timeout: 2)
                      || app.staticTexts["Notes"].waitForExistence(timeout: 2),
                      "Notes section should be present")
        let emptyCue = app.staticTexts["No folders yet"].waitForExistence(timeout: 3)
            || app.buttons["New Folder"].waitForExistence(timeout: 2)
            || app.buttons["library-new-project"].waitForExistence(timeout: 2)
        XCTAssertTrue(emptyCue, "Folders section should offer an empty cue or New Folder")
    }

    func testLibraryListsStandaloneNotesWithoutPeriodHeadings() {
        let app = launchedApp()
        XCTAssertTrue(app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Random thoughts at night"))
            .firstMatch
            .waitForExistence(timeout: 8), "seeded notes should appear under Notes")
        XCTAssertFalse(app.staticTexts["Today"].exists, "period headings are retired")
        XCTAssertFalse(app.staticTexts["Previous 7 Days"].exists)
        XCTAssertFalse(app.buttons["Browse older notes"].exists)
        XCTAssertFalse(app.buttons["Show all 7"].exists)
    }

    func testLibraryFooterOffersCalendarAndSettings() {
        let app = launchedApp()
        XCTAssertTrue(app.buttons["Calendar"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Profile"].exists)
        XCTAssertFalse(app.buttons["Settings"].exists)
        XCTAssertTrue(app.buttons["New voice note"].exists, "Quick Voice stays in the header")
    }

    func testEmptyLibraryNamesBothEmptyStates() {
        let app = launchedApp(seed: nil)
        XCTAssertTrue(app.staticTexts["No folders yet"].waitForExistence(timeout: 8))
        let notesEmpty = app.staticTexts["No standalone notes"].waitForExistence(timeout: 5)
            || app.staticTexts["No notes yet"].waitForExistence(timeout: 2)
        XCTAssertTrue(notesEmpty)
        XCTAssertTrue(app.buttons["New note"].exists)
        XCTAssertFalse(app.buttons["Browse older notes"].exists)
    }

    func testAllNotesRemainReachableWithoutAnArchiveScreen() {
        let app = launchedApp(seed: "-seedOlderNotesOnly")
        // Older seeds used to hide behind Browse older notes; the unified library lists them all.
        XCTAssertFalse(app.buttons["Browse older notes"].exists)
        XCTAssertFalse(app.navigationBars["All Notes"].exists)
    }
}

/// A conflict copy is labeled, and Keep Both clears that label without changing the words.
final class ConflictCopyUITests: XCTestCase {
    func testKeepBothClearsTheNoticeAndLeavesTheWords() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-seedConflictCopy"]
        app.launch()

        let copy = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                        "library-note-", "Another version from another device")
        ).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 15), "the conflict copy was not labeled in the library")
        copy.tap()

        XCTAssertTrue(app.buttons["Keep Both"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Delete This Copy"].exists)
        let before = app.textViews.firstMatch.value as? String ?? ""
        XCTAssertTrue(before.contains("Buy milk and bread."), "the copy's words changed before Keep Both: \(before)")

        app.buttons["Keep Both"].tap()
        XCTAssertTrue(app.buttons["Keep Both"].waitForNonExistence(timeout: 5))
        let after = app.textViews.firstMatch.value as? String ?? ""
        XCTAssertTrue(after.contains("Buy milk and bread."), "Keep Both rewrote the words: \(after)")
    }
}
