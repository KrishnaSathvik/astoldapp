import XCTest

/// A1 — the app is killed mid-recording, and the next launch still has the words (2026-11-11).
///
/// The first launch uses the **real** microphone and nothing else: no fake recorder, and nothing is
/// ever sent, because the capture is killed before Done. The relaunch stands in only for the network
/// (`-voiceFakeSuccess`), so a Transcribe tap never leaves the simulator. `terminate()` ends the
/// process without any chance to finish the file — the force-quit / crash case.
///
/// Needs microphone access for the app on the simulator (`xcrun simctl privacy <device> grant microphone
/// com.astold.app`); without it the recorder cannot start and the test says so instead of passing.
final class VoiceTerminationRecoveryUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private static let interruptedTitle = "We saved a recording from when As Told last closed."

    private func noteRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "library-note-"))
    }

    /// Records with the real microphone, then kills the app before the capture can finish.
    private func recordThenKill() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore"]
        app.launch()
        XCTAssertTrue(app.buttons["New voice note"].waitForExistence(timeout: 15), "Home did not appear")
        app.buttons["New voice note"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10),
                      "the real recorder did not start — is microphone access granted on this simulator?")
        sleep(3)
        app.terminate()
    }

    private func relaunch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedWelcome", "YES", "-voiceFakeSuccess"]
        app.launch()
        return app
    }

    func testARecordingKilledMidCaptureIsOfferedBackAndBecomesANoteOnlyWhenAsked() {
        recordThenKill()
        let app = relaunch()

        XCTAssertTrue(app.staticTexts[Self.interruptedTitle].waitForExistence(timeout: 15),
                      "the recording the killed process left behind was not offered back")
        XCTAssertTrue(app.buttons["Delete Recording"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "Transcribe").count, 1, "one recording, one control")
        XCTAssertEqual(noteRows(app).count, 0, "a note was made before anybody asked")

        app.buttons["Transcribe"].tap()
        let transcript = app.textViews.containing(
            NSPredicate(format: "value CONTAINS %@", "This is what the recording said.")
        ).firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 15), "the recovered recording never became a note")
    }

    func testDeletingTheRecoveredRecordingMeansItIsNeverOfferedAgain() {
        recordThenKill()
        var app = relaunch()
        XCTAssertTrue(app.buttons["Delete Recording"].waitForExistence(timeout: 15))
        app.buttons["Delete Recording"].tap()
        XCTAssertTrue(app.buttons["New voice note"].waitForExistence(timeout: 10))
        XCTAssertEqual(noteRows(app).count, 0)

        app.terminate()
        app = relaunch()
        XCTAssertTrue(app.buttons["New voice note"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts[Self.interruptedTitle].waitForExistence(timeout: 3),
                       "a deleted recording came back")
    }

    /// Closing the offer without choosing is not a choice: the recording is still there next launch.
    func testDismissingTheOfferKeepsTheRecording() {
        recordThenKill()
        var app = relaunch()
        XCTAssertTrue(app.staticTexts[Self.interruptedTitle].waitForExistence(timeout: 15))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["New voice note"].waitForExistence(timeout: 10))

        app.terminate()
        app = relaunch()
        XCTAssertTrue(app.staticTexts[Self.interruptedTitle].waitForExistence(timeout: 15),
                      "dismissing the offer lost the recording")
        app.buttons["Delete Recording"].tap()
    }
}
