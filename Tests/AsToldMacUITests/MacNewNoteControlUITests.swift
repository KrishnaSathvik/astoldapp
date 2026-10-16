import XCTest

/// The Mac's two ways to start a note (owner decision 2026-10-12): New Note is a direct click, New Voice
/// Note sits in its dropdown, in the File menu, and on ⇧⌘R. The sidebar has no microphone of its own;
/// the editor toolbar's mic speaks into the open note.
///
/// Launches with an in-memory library (no real notes, no sync) and a simulated microphone. Quick Voice
/// is always cancelled, so nothing is ever sent for transcription.
final class MacNewNoteControlUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-inMemoryStore", "-macVoiceSimulatedMic"]
        launchUntilTheLibraryWindowAppears()
    }

    override func tearDown() {
        app.terminate()
    }

    /// A background launch can idle with no window. Activate, and relaunch once if it is still missing.
    private func launchUntilTheLibraryWindowAppears() {
        app.launch()
        app.activate()
        if app.windows.firstMatch.waitForExistence(timeout: 8) { return }
        app.terminate()
        app.launch()
        app.activate()
        XCTAssertTrue(
            app.windows.firstMatch.waitForExistence(timeout: 10),
            "the library window never appeared (windows=\(app.windows.count))"
        )
    }

    // The sidebar container's identifier overrides its children's, so these are found by role and label:
    // a native split button is a pop-up button holding the primary button and the arrow.
    private var newNote: XCUIElement { app.popUpButtons["New Note"].firstMatch }
    private var newNotePrimary: XCUIElement { newNote.buttons.firstMatch }
    private var newNoteArrow: XCUIElement { newNote.menuButtons.firstMatch }
    /// An open note is the body's text view.
    private var editor: XCUIElement { app.textViews.firstMatch }
    private var quickVoice: XCUIElement { app.sheets.firstMatch }

    func testTheSidebarHasNoStandaloneMicrophone() {
        XCTAssertTrue(
            newNote.waitForExistence(timeout: 10),
            "New Note was not a pop-up button (windows=\(app.windows.count))"
        )
        XCTAssertFalse(app.buttons["Quick Voice"].exists)
        XCTAssertFalse(app.buttons["New Voice Note"].exists, "voice is in the dropdown, not a separate button")
    }

    func testClickingNewNoteCreatesATypedNoteStraightAway() {
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        newNotePrimary.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a click opens a new note, no menu in between")
        XCTAssertFalse(quickVoice.exists, "a click never starts voice")
    }

    func testNewVoiceNoteFromTheDropdownOpensQuickVoice() {
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        newNoteArrow.click()
        // Scoped to this control's menu: the File menu has an item of the same name.
        let item = newNote.menuItems["New Voice Note"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        XCTAssertTrue(newNote.menuItems["New Note"].exists)
        item.click()
        XCTAssertTrue(quickVoice.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quickVoice.waitForNonExistence(timeout: 5), "Escape cancels Quick Voice")
    }

    func testKeyboardCreatesBothKindsOfNote() {
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "⌘N creates a typed note")

        app.typeKey("r", modifierFlags: [.command, .shift])
        XCTAssertTrue(quickVoice.waitForExistence(timeout: 5), "⇧⌘R opens Quick Voice")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quickVoice.waitForNonExistence(timeout: 5))
    }

    func testAConflictCopyOffersKeepBothWithoutRewritingTheWords() {
        app.terminate()
        app.launchArguments += ["-seedConflictCopy"]
        launchUntilTheLibraryWindowAppears()
        XCTAssertTrue(
            app.staticTexts["Another version from another device"].waitForExistence(timeout: 10)
        )
        XCTAssertTrue(app.buttons["Keep Both"].exists)
        XCTAssertTrue(app.buttons["Delete This Copy"].exists)
        let before = app.textViews.firstMatch.value as? String ?? ""
        XCTAssertTrue(before.contains("Buy milk and bread."), "the copy's words were not in the editor: \(before)")
        app.buttons["Keep Both"].click()
        XCTAssertTrue(app.buttons["Keep Both"].waitForNonExistence(timeout: 5))
        let after = app.textViews.firstMatch.value as? String ?? ""
        XCTAssertTrue(after.contains("Buy milk and bread."), "Keep Both rewrote the words: \(after)")
    }

    func testTheFileMenuOffersNewVoiceNote() {
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        XCTAssertTrue(app.menuItems["New Note"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.menuItems["New Voice Note"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }
}
