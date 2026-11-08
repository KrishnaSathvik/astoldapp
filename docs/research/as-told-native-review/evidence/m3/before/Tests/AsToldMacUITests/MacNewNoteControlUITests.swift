import XCTest

/// The redesigned Mac window: two panels, folders that open in the workspace, New Note and New Voice
/// Note on the sidebar, search in the toolbar, and Settings without a profile.
///
/// Launches with an in-memory library (no real notes, no sync) and a simulated microphone. Quick Voice
/// is always cancelled, so nothing is ever sent for transcription.
final class MacNewNoteControlUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-inMemoryStore", "-macVoiceSimulatedMic", "-ApplePersistenceIgnoreState", "YES"]
    }

    override func tearDown() {
        app.terminate()
    }

    /// A background launch can idle with no window. Activate, and relaunch once if it is still missing.
    private func launch(_ extra: [String] = []) {
        app.launchArguments += extra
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

    private var newNote: XCUIElement { element("mac-new-standalone-note") }
    private var newVoice: XCUIElement { element("mac-new-voice-note") }
    /// An open note is the body's text view.
    private var editor: XCUIElement { app.textViews.firstMatch }
    private var quickVoice: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "mac-quick-voice").firstMatch
    }
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    // MARK: - Chrome

    func testTheWindowHasNoProfileEllipsisOrToolbarCompose() {
        launch()
        XCTAssertTrue(newNote.waitForExistence(timeout: 10), "New Note lives in the sidebar")
        XCTAssertTrue(newVoice.exists, "New Voice Note lives in the sidebar")
        XCTAssertFalse(element("mac-new-note-button").exists, "no compose button in the toolbar")
        XCTAssertFalse(element("mac-profile").exists, "no avatar")
        XCTAssertFalse(element("mac-library-more").exists, "no Select Notes ellipsis")
        XCTAssertFalse(app.buttons["Quick Voice"].exists)
        XCTAssertTrue(element("mac-sidebar-search").exists, "search lives at the foot of the sidebar")
    }

    func testClickingComposeCreatesATypedNoteStraightAway() {
        launch()
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a new note opens with no menu in between")
        XCTAssertFalse(quickVoice.exists, "a new note never starts voice")
    }

    func testNewVoiceNoteFromTheSidebarOpensQuickVoice() {
        launch()
        XCTAssertTrue(newVoice.waitForExistence(timeout: 10))
        newVoice.click()
        XCTAssertTrue(quickVoice.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quickVoice.waitForNonExistence(timeout: 5), "Escape cancels Quick Voice")
    }

    func testKeyboardCreatesBothKindsOfNote() {
        launch()
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "⌘N creates a typed note")

        app.typeKey("r", modifierFlags: [.command, .shift])
        XCTAssertTrue(quickVoice.waitForExistence(timeout: 5), "⇧⌘R opens Quick Voice")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quickVoice.waitForNonExistence(timeout: 5))
    }

    func testTheFileMenuOffersNewNoteVoiceNoteAndFolder() {
        launch()
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        XCTAssertTrue(app.menuItems["New Note"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.menuItems["New Voice Note"].exists)
        XCTAssertTrue(app.menuItems["New Folder"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    // MARK: - Folders in the workspace

    func testAFolderOpensItsNotesInTheWorkspaceAndANoteOpensInPlace() {
        launch(["-seedLibrary"])
        let learning = app.outlines.staticTexts["Learning"].firstMatch
        XCTAssertTrue(learning.waitForExistence(timeout: 10))
        XCTAssertFalse(app.outlines.staticTexts["Yellowstone notes"].exists,
                       "a folder's notes are never nested in the sidebar")
        learning.click()

        XCTAssertTrue(element("mac-folder-view").waitForExistence(timeout: 5))
        XCTAssertFalse(element("mac-folder-new-note").exists, "a folder page does not repeat New Note")
        XCTAssertTrue(app.staticTexts["3 notes"].exists)
        let yellowstone = element("mac-folder-view").buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch
        XCTAssertTrue(yellowstone.exists)
        yellowstone.click()

        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the note opens in the same workspace")
        XCTAssertTrue(element("mac-back").exists, "Back to Learning")
        element("mac-back").click()
        XCTAssertTrue(element("mac-folder-view").waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows.count, 1, "nothing opened another window")
    }

    func testNewNoteInAFolderStaysInThatFolder() {
        launch(["-seedLibrary"])
        let work = app.outlines.staticTexts["Work"].firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 10))
        work.click()
        XCTAssertTrue(app.staticTexts["2 notes"].waitForExistence(timeout: 5))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.click()
        editor.typeText("Agenda for Monday")
        element("mac-back").click()
        XCTAssertTrue(app.staticTexts["3 notes"].waitForExistence(timeout: 5))
    }

    func testCreatingAFolderOpensItsEmptyList() {
        launch(["-seedLibrary"])
        let plus = element("mac-new-folder")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        plus.click()
        let name = app.dialogs.textFields.firstMatch.exists ? app.dialogs.textFields.firstMatch
                                                            : app.sheets.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Trips")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["No notes in Trips yet."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.outlines.staticTexts["Trips"].exists)
        XCTAssertEqual(app.windows.count, 1)
    }

    // MARK: - Editor

    /// Real folder navigation complements the hosted editor's exact timestamp/disk assertions.
    /// This launch is explicitly in memory and contains only the existing synthetic seed library.
    @MainActor
    func testM1TitleSurvivesBodyEditAndFolderNavigation() {
        app.launchArguments += ["-seedLibrary"]
        app.launch()
        app.activate()
        if !app.windows.firstMatch.waitForExistence(timeout: 8) {
            // The production New Note command opens the main window when none is focused.
            app.typeKey("n", modifierFlags: .command)
        }
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        let learning = app.outlines.staticTexts["Learning"].firstMatch
        XCTAssertTrue(learning.waitForExistence(timeout: 5))
        learning.click()
        let initialRow = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch
        XCTAssertTrue(initialRow.waitForExistence(timeout: 5))
        initialRow.click()
        let savedRow = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'M1 Synthetic'")).firstMatch
        // The workspace's outer identifier replaces child identifiers in the current AX tree.
        let title = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Title'")).firstMatch
        let back = app.buttons["Back to Learning"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.click()
        app.typeKey("a", modifierFlags: .command)
        // Double spaces are covered by native insertion tests; keyboard double-space can
        // intentionally trigger the system's period substitution before persistence sees it.
        title.typeText(" M1 Synthetic ")
        back.click()
        XCTAssertTrue(savedRow.waitForExistence(timeout: 5))
        func reopen() {
            let row = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH 'M1 Synthetic'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.click()
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.value as? String, " M1 Synthetic ")
        }
        reopen()
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText("M1 synthetic body edit")
        back.click()
        XCTAssertTrue(savedRow.waitForExistence(timeout: 5))
        reopen()
        XCTAssertEqual(editor.value as? String, "M1 synthetic body edit")
        // Leave an untouched reopened editor through the production Back action as well.
        back.click()
        XCTAssertTrue(savedRow.waitForExistence(timeout: 5))
        reopen()
        XCTAssertEqual(editor.value as? String, "M1 synthetic body edit")
    }

    func testTheStyleChooserShowsAllThreeTextStyles() {
        launch(["-seedLibrary", "-openNote", "Yellowstone notes"])
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        let aa = element("mac-style-button")
        XCTAssertTrue(aa.waitForExistence(timeout: 5))
        aa.click()
        XCTAssertTrue(element("mac-style-body").waitForExistence(timeout: 5))
        XCTAssertTrue(element("mac-style-heading").exists)
        XCTAssertTrue(element("mac-style-subheading").exists)
        element("mac-style-subheading").click()
        XCTAssertTrue(element("mac-style-body").waitForNonExistence(timeout: 5), "choosing closes the chooser")
        XCTAssertTrue(editor.exists)
    }

    func testAConflictCopyOffersKeepBothWithoutRewritingTheWords() {
        launch(["-seedConflictCopy"])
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

    // MARK: - Search, Calendar, Settings

    func testSearchFromTheSidebarOpensAResultInItsFolder() {
        launch(["-seedLibrary"])
        let field = element("mac-sidebar-search")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.click()
        field.typeText("geysers")
        XCTAssertTrue(app.staticTexts["1 Result"].waitForExistence(timeout: 5))
        let result = element("mac-search").cells.firstMatch
        XCTAssertTrue(result.exists)
        result.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(element("mac-back").exists, "the note opened inside Learning")
    }

    /// Mac Settings mirrors the iPhone's (changed 2026-10-19): the optional name at the top, and no
    /// device housekeeping in the page — Forget This Mac is in the app menu.
    func testSettingsMatchesTheIPhoneAndKeepsForgetThisMacInTheMenu() {
        launch()
        let settings = element("mac-open-settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.click()
        XCTAssertTrue(element("mac-settings").waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["Display name, optional"].exists, "the iPhone's name field")
        XCTAssertFalse(app.buttons["Forget This Mac…"].exists, "not in Settings")
    }

    func testCalendarOpensInTheWorkspace() {
        launch(["-seedLibrary"])
        let calendar = element("mac-open-calendar")
        XCTAssertTrue(calendar.waitForExistence(timeout: 10))
        calendar.click()
        XCTAssertTrue(element("mac-calendar").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Today"].exists)
    }
}
