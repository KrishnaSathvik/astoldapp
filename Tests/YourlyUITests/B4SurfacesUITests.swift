import XCTest

/// Phase B4 presentation contracts: voice panels, Settings, the lock screen and the folder sheets.
/// Behaviour tests for the same surfaces (voice retry, lock isolation, folder failures) live in
/// `VoiceRetryUITests`, `NavigationUITests` and `NavigationHandoffUITests` and are unchanged.
/// Standards: docs/research/as-told-design-audit/PHASE_B4_VOICE_SETTINGS_SHEETS.md.
final class B4SurfacesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private static let largestText = ["-UIPreferredContentSizeCategoryName",
                                      "UICTContentSizeCategoryAccessibilityXXXL"]

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-hasCompletedWelcome", "YES", "-resetStore", "-iCloudSyncEnabled", "NO"]
        if !extra.contains("-debugLockCode") { args += ["-appLockEnabled", "NO"] }
        app.launchArguments = args + extra
        app.launch()
        return app
    }

    /// At least 44 × 44, and wholly on screen.
    private func assertTarget(_ element: XCUIElement, in app: XCUIApplication,
                              file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "missing \(element)", file: file, line: line)
        let frame = element.frame
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(frame.width, 44, "\(element.label) \(frame)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.height, 44, "\(element.label) \(frame)", file: file, line: line)
        XCTAssertTrue(screen.contains(frame), "\(element.label) \(frame) is off screen \(screen)", file: file, line: line)
    }

    // MARK: Settings

    func testSettingsTogglesHaveRealLabels() {
        let app = launch(["-seedLibraryHome", "-openSettings"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        let lock = app.switches["settings-app-lock"]
        XCTAssertTrue(lock.waitForExistence(timeout: 5))
        XCTAssertFalse(lock.label.isEmpty, "the App Lock switch has no accessible name")
        let sync = app.switches["iCloud Sync"]
        XCTAssertTrue(sync.exists, "the iCloud switch lost its name")
        // The label is part of the control's accessibility element (one name, one switch), spanning
        // the row. The touch target is the system switch itself, as in Apple's Settings: a tap on the
        // words does not flip it (verified 2026-11-24), so no assertion claims it does.
        XCTAssertGreaterThan(lock.frame.width, 300, "the label is not part of the App Lock element")
        XCTAssertGreaterThan(sync.frame.width, 300, "the label is not part of the iCloud Sync element")
        // Operating it still works: on the simulator (no biometry) turning the lock on opens code setup.
        lock.switches.firstMatch.tap()
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 5), "the App Lock switch did not operate")
    }

    @MainActor func testSettingsAtTheLargestTextPassesTheAudit() throws {
        let app = launch(["-seedLibraryHome", "-openSettings"] + Self.largestText)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        let lock = app.switches["settings-app-lock"]
        XCTAssertTrue(lock.waitForExistence(timeout: 5))
        for _ in 0..<4 where !lock.isHittable { app.swipeUp() }
        assertTarget(lock, in: app)
        try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription]) { issue in
            // The system navigation bar title truncates at AX sizes; it is not ours to fix.
            issue.auditType == .sufficientElementDescription && issue.element?.elementType == .navigationBar
        }
    }

    func testRestoreIsAFullTargetInRecentlyDeleted() {
        let app = launch(["-seedSampleNotes"])
        let note = app.staticTexts["Random thoughts at night"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        note.swipeLeft()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 5))
        app.buttons["Profile"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8))
        let restore = app.buttons["Restore Random thoughts at night"]
        for _ in 0..<4 where !restore.isHittable { app.swipeUp() }
        assertTarget(restore, in: app)
        restore.tap()
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5), "Restore did not restore")
    }

    // MARK: Lock

    func testCodeEntryFitsAndSaysWhenACodeIsWrong() {
        let app = launch(["-seedSampleNotes", "-debugLockCode", "123456"])
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 15))
        for key in ["1", "0", "Delete"] { assertTarget(app.buttons[key], in: app) }
        for _ in 0..<6 { app.buttons["9"].tap() }
        let detail = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "doesn't match")).firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "a wrong code must say so")
        // The right code still opens it: presentation never stands between the owner and the notes.
        for digit in "123456" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8), "the right code did not unlock")
    }

    func testCodeEntryAtTheLargestTextKeepsEveryKeyReachable() {
        let app = launch(["-seedSampleNotes", "-debugLockCode", "123456"] + Self.largestText)
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 15))
        for key in ["1", "3", "0", "Delete"] {
            let button = app.buttons[key]
            // "Reachable" is the whole key on screen, not just its centre: on a 667-pt SE at AX5 the
            // bottom row's centre is visible while its lower edge is not, and `isHittable` alone never
            // scrolled it into view (B7).
            for _ in 0..<3 where !button.isHittable
                || !app.windows.firstMatch.frame.contains(button.frame) { app.swipeUp() }
            assertTarget(button, in: app)
        }
        for digit in "123456" {
            let button = app.buttons[String(digit)]
            for _ in 0..<3 where !button.isHittable { app.swipeUp() }
            button.tap()
        }
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8), "the code did not unlock at AX5")
    }

    func testAWaitDisablesTheKeysAndSaysHowLong() {
        let app = launch(["-seedSampleNotes", "-debugLockCode", "123456"])
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 15))
        for _ in 0..<5 { for _ in 0..<6 { app.buttons["9"].tap() } }
        let detail = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Try again in")).firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "a wait must say how long")
        XCTAssertFalse(app.buttons["1"].isEnabled, "keys must be disabled during the wait")
    }

    // MARK: Folder sheets

    func testNewFolderSheetKeepsTheFieldAboveTheKeyboardAndCreates() {
        let app = launch(["-seedMinimalFolder"])
        XCTAssertTrue(app.buttons["New Folder"].waitForExistence(timeout: 15))
        app.buttons["New Folder"].tap()
        let name = app.textFields["new-folder-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "New Folder should open with the keyboard")
        XCTAssertLessThanOrEqual(name.frame.maxY, keyboard.frame.minY, "the field is behind the keyboard")
        assertTarget(app.buttons["Create folder"], in: app)
        XCTAssertFalse(app.buttons["Create folder"].isEnabled, "an empty name must not be creatable")
        name.typeText("Trips")
        XCTAssertTrue(app.buttons["Create folder"].isEnabled)
        app.buttons["Create folder"].tap()
        XCTAssertTrue(app.buttons["Back to Trips"].waitForExistence(timeout: 10), "the new folder did not open")
    }

    func testNewFolderAtTheLargestTextKeepsTheFieldAboveTheKeyboard() {
        let app = launch(["-seedMinimalFolder"] + Self.largestText)
        let button = app.buttons["New Folder"]
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        button.tap()
        let name = app.textFields["new-folder-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(name.frame.maxY, keyboard.frame.minY, "the field is behind the keyboard at AX5")
        assertTarget(app.buttons["Cancel"], in: app)
    }

    func testATypedFolderNameIsNotLostToASwipeAndCancelStillCloses() {
        let app = launch(["-seedMinimalFolder"])
        XCTAssertTrue(app.buttons["New Folder"].waitForExistence(timeout: 15))
        app.buttons["New Folder"].tap()
        let name = app.textFields["new-folder-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Half typed")
        let start = app.staticTexts["New Folder"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(name.waitForExistence(timeout: 2))
        XCTAssertEqual(name.value as? String, "Half typed", "a swipe threw the typed name away")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5), "Cancel did not close New Folder")
        XCTAssertFalse(app.staticTexts["Half typed"].exists, "Cancel must not create a folder")
    }

    @MainActor func testMoveSheetRowsAreTargetsAndMarkTheCurrentPlace() throws {
        let app = launch(["-seedSampleNotes"])
        let note = app.staticTexts["Random thoughts at night"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        note.press(forDuration: 1)
        app.buttons["Move to Folder…"].tap()
        let standalone = app.scrollViews.buttons["Standalone Notes"]
        XCTAssertTrue(standalone.waitForExistence(timeout: 5))
        XCTAssertTrue(standalone.isSelected, "the current place must carry the selected trait")
        let learning = app.scrollViews.buttons["Learning"]
        Thread.sleep(forTimeInterval: 1)   // let the sheet finish presenting before measuring
        assertTarget(learning, in: app)
        XCTAssertFalse(learning.isSelected)
        print("move-sheet Cancel \(app.buttons["Cancel"].frame)")
        try app.performAccessibilityAudit(for: .hitRegion)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Move to Folder"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(note.exists, "Cancel must not move the note")
    }

    // MARK: Voice

    private func quickVoice(_ extra: [String]) -> XCUIApplication {
        let app = launch(["-seedLibraryHome"] + extra)
        XCTAssertTrue(app.buttons["New voice note"].waitForExistence(timeout: 15))
        app.buttons["New voice note"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10), "the capture did not start")
        return app
    }

    func testFailureActionsAtTheLargestTextAreReachable() {
        let app = quickVoice(["-voiceFakeFailure"] + Self.largestText)
        assertTarget(app.buttons["Done"], in: app)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Retry"].waitForExistence(timeout: 10))
        assertTarget(app.buttons["Retry"], in: app)
        assertTarget(app.buttons["Delete Recording"], in: app)
    }

    func testConsentActionsAreReachableAndCancelSendsNothing() {
        let app = quickVoice(["-voiceFakeConsent", "-voiceTranscriptionConsent", "NO"] + Self.largestText)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 8))
        assertTarget(app.buttons["Continue"], in: app)
        assertTarget(app.buttons["Cancel"], in: app)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Continue"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["This is what the recording said."].exists, "declining sent the recording")
    }

    func testNoSpeechOffersTryAgain() {
        let app = quickVoice(["-voiceFakeNoSpeech"])
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Try Again"].waitForExistence(timeout: 10))
        assertTarget(app.buttons["Try Again"], in: app)
        assertTarget(app.buttons["Cancel"], in: app)
    }

    func testPausedSaysPausedAndResumes() {
        let app = quickVoice(["-voiceFakeSuccess"])
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any)["quick-voice"].label, "Paused")
        assertTarget(app.buttons["Resume"], in: app)
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
    }

    func testRecoveredRecordingAtTheLargestTextIsReachable() {
        let app = launch(["-seedLibraryHome", "-seedRetainedRecording", "-voiceFakeSuccess"] + Self.largestText)
        let delete = app.buttons["Delete Recording"]
        XCTAssertTrue(delete.waitForExistence(timeout: 15))
        for _ in 0..<3 where !delete.isHittable { app.swipeUp() }
        assertTarget(delete, in: app)
    }
}
