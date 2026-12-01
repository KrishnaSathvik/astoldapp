import XCTest

/// Phase B4 screenshot evidence: voice, Settings, App Lock and the folder sheets, reached by real taps
/// on synthetic data. **Not a test of behaviour** — it asserts only that each state was reached, and is
/// skipped unless `B4_CAPTURE_DIR` is set (pass `TEST_RUNNER_B4_CAPTURE_DIR` to `xcodebuild`). The
/// prefix (`B4_CAPTURE_PREFIX`, e.g. `max-light`) and largest-text switch (`B4_CAPTURE_AX=1`) are set
/// the same way. Appearance is the simulator's (`simctl ui … appearance`).
///
/// Every voice state uses the DEBUG stand-in recorder and transcription; nothing is sent anywhere.
/// The permission-denied state needs the microphone revoked first (`simctl privacy … revoke
/// microphone com.astold.app`). Lock states use the in-memory `-debugLockCode` store.
final class B4EvidenceCaptureUITests: XCTestCase {
    private var directory: URL!
    private var prefix = ""
    private var largestText = false

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["B4_CAPTURE_DIR"], !dir.isEmpty else {
            throw XCTSkip("B4 evidence capture runs only when B4_CAPTURE_DIR is set")
        }
        directory = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        prefix = env["B4_CAPTURE_PREFIX"] ?? "shot"
        largestText = env["B4_CAPTURE_AX"] == "1"
        continueAfterFailure = true
    }

    // MARK: Helpers

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-hasCompletedWelcome", "YES", "-resetStore", "-iCloudSyncEnabled", "NO",
                    "-appTheme", "system"]
        if !extra.contains("-appLockEnabled") && !extra.contains("-debugLockCode") {
            args += ["-appLockEnabled", "NO"]
        }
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
        let url = directory.appendingPathComponent("\(prefix)-\(name).png")
        try? data.write(to: url)
    }

    private func startQuickVoice(_ fakes: [String]) -> XCUIApplication {
        let app = launch(["-seedLibraryHome"] + fakes)
        let mic = app.buttons["New voice note"]
        XCTAssertTrue(mic.waitForExistence(timeout: 15))
        mic.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10), "capture did not start")
        return app
    }

    // MARK: Voice

    func testVoiceRecordingAndPaused() {
        let app = startQuickVoice(["-voiceDemoLevels"])
        Thread.sleep(forTimeInterval: 3)
        shot("voice-recording")
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        shot("voice-paused")
    }

    func testVoiceTranscribing() {
        let app = startQuickVoice(["-voiceFakeSlow"])
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Done"].tap()
        shot("voice-transcribing", settle: 1.5)
    }

    func testVoiceConsent() {
        let app = startQuickVoice(["-voiceFakeConsent", "-voiceTranscriptionConsent", "NO"])
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 8), "consent did not appear")
        shot("voice-consent")
    }

    func testVoiceFailureRetained() {
        let app = startQuickVoice(["-voiceFakeFailure"])
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Retry"].waitForExistence(timeout: 10), "failure did not appear")
        shot("voice-failure")
    }

    func testVoiceNoSpeech() {
        let app = startQuickVoice(["-voiceFakeNoSpeech"])
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Try Again"].waitForExistence(timeout: 10), "no-speech did not appear")
        shot("voice-nospeech")
    }

    /// Needs the microphone revoked for the app before the run.
    func testVoicePermissionDenied() {
        let app = launch(["-seedLibraryHome"])
        let mic = app.buttons["New voice note"]
        XCTAssertTrue(mic.waitForExistence(timeout: 15))
        mic.tap()
        XCTAssertTrue(app.buttons["Open Settings"].waitForExistence(timeout: 10), "permission state did not appear")
        shot("voice-permission")
    }

    func testInNoteRecordingAndPaused() {
        let app = launch(["-seedVoiceDemo", "-openSeededNote", "-autoStartVoice", "-voiceHold",
                          "-voiceDemoLevels"])
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 15), "in-note capture did not start")
        Thread.sleep(forTimeInterval: 3)
        shot("innote-recording")
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        shot("innote-paused")
    }

    func testRecoveredRecording() {
        let app = launch(["-seedLibraryHome", "-seedRetainedRecording", "-voiceFakeSuccess"])
        XCTAssertTrue(app.buttons["Delete Recording"].waitForExistence(timeout: 15), "recovery did not appear")
        shot("voice-recovered", settle: 1.2)
    }

    // MARK: Settings

    func testSettings() {
        let app = launch(["-seedLibraryHome", "-openSettings"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        shot("settings-top")
        app.swipeUp()
        shot("settings-bottom")
    }

    func testSettingsWithRecentlyDeleted() {
        let app = launch(["-seedSampleNotes"])
        let note = app.staticTexts["Random thoughts at night"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        note.swipeLeft()
        let delete = app.buttons["Delete"]
        if delete.waitForExistence(timeout: 5) { delete.tap() }
        Thread.sleep(forTimeInterval: 1)
        app.buttons["Profile"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8))
        app.swipeUp()
        app.swipeUp()
        shot("settings-deleted")
    }

    func testThemeAboutPrivacy() {
        var app = launch(["-openTheme"])
        XCTAssertTrue(app.navigationBars["Theme"].waitForExistence(timeout: 15))
        shot("settings-theme")
        app.terminate()
        app = launch(["-openPrivacy"])
        XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 15))
        shot("settings-privacy")
        app.swipeUp(); app.swipeUp(); app.swipeUp()
        shot("settings-privacy-links")
        app.terminate()
        app = launch(["-openAbout"])
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15))
        shot("settings-about")
    }

    // MARK: App Lock

    func testLockDeviceAuthentication() {
        let app = launch(["-seedSampleNotes", "-appLockEnabled", "YES"])
        XCTAssertTrue(app.buttons["lock-unlock"].waitForExistence(timeout: 15))
        shot("lock-device", settle: 1.5)
    }

    func testLockCodeEntryWrongAndCountdown() {
        let app = launch(["-seedSampleNotes", "-debugLockCode", "123456"])
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 15))
        shot("lock-code")
        for _ in 0..<6 { app.buttons["9"].tap() }
        shot("lock-code-wrong")
        for _ in 0..<4 {
            for _ in 0..<6 { app.buttons["9"].tap() }
        }
        shot("lock-code-countdown", settle: 1.2)
    }

    func testLockCodeSetupFromSettings() {
        let app = launch(["-seedLibraryHome", "-openSettings"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        let toggle = app.switches.element(boundBy: 0)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        if !app.buttons["1"].waitForExistence(timeout: 5) {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 8), "setup did not open")
        shot("lock-setup")
        for _ in 0..<6 { app.buttons["1"].tap() }
        for _ in 0..<6 { app.buttons["2"].tap() }
        shot("lock-setup-mismatch")
    }

    // MARK: Folders

    func testNewFolder() {
        let app = launch(["-seedLibraryHome", "-openNewFolder"])
        let name = app.textFields["new-folder-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        shot("folder-new-empty", settle: 1.2)
        name.typeText("Trips")
        shot("folder-new-named")
    }

    func testNewFolderCreateFailure() {
        let app = launch(["-seedMinimalFolder", "-failFolderWrites", "create"])
        XCTAssertTrue(app.buttons["New Folder"].waitForExistence(timeout: 15))
        app.buttons["New Folder"].tap()
        let name = app.textFields["new-folder-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Trips")
        app.buttons["Create folder"].tap()
        XCTAssertTrue(app.buttons["retry-note-save"].waitForExistence(timeout: 5))
        shot("folder-new-failure")
    }

    private func openMove(_ app: XCUIApplication, note title: String) {
        let note = app.staticTexts[title]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        note.press(forDuration: 1)
        let move = app.buttons["Move to Folder…"]
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        move.tap()
        XCTAssertTrue(app.staticTexts["Move to Folder"].waitForExistence(timeout: 5))
    }

    func testMoveToFolder() {
        let app = launch(["-seedSampleNotes"])
        openMove(app, note: "Random thoughts at night")
        shot("folder-move", settle: 1.2)
    }

    func testMoveToFolderFailure() {
        let app = launch(["-seedSampleNotes", "-failFolderWrites", "move"])
        openMove(app, note: "Random thoughts at night")
        let destination = app.scrollViews.buttons["Learning"]
        XCTAssertTrue(destination.waitForExistence(timeout: 5))
        destination.tap()
        XCTAssertTrue(app.buttons["retry-note-save"].waitForExistence(timeout: 5))
        shot("folder-move-failure")
    }
}
