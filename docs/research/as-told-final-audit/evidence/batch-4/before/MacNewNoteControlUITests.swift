import XCTest

/// The redesigned Mac window: two panels, folders that open in the workspace, New Note and New Voice
/// Note on the sidebar, search at its foot, and Settings without a profile.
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

    private func launch(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
        app.activate()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10),
                      "the library window never appeared (windows=\(app.windows.count))")
    }

    // SwiftUI's outer container identifiers can replace child identifiers in the AX tree.
    // Use the controls' spoken labels, as the existing editor lifecycle checks do.
    private var newNote: XCUIElement { app.buttons["New Note, not in a folder"] }
    private var newVoice: XCUIElement { app.outlines.buttons["New Voice Note"] }
    private var sidebarSearch: XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search'")).firstMatch
    }
    /// An open note is the body's text view.
    private var editor: XCUIElement { app.textViews.firstMatch }
    private var quickVoice: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "mac-quick-voice").firstMatch
    }
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func testEmptyLibraryRevealsSidebarWhenStartingFirstNote() {
        launch()
        XCTAssertEqual(app.outlines.count, 0)
        XCTAssertTrue(app.buttons["New Note"].waitForExistence(timeout: 5))
        app.buttons["New Note"].click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(sidebarSearch.waitForExistence(timeout: 5))
        XCTAssertTrue(newNote.isHittable)
        editor.click()
        editor.typeText("My first synthetic note")
        XCTAssertTrue(sidebarSearch.exists)
    }

    func testEmptyLibraryCanCreateFirstFolderWithoutSidebar() {
        launch()
        XCTAssertEqual(app.outlines.count, 0)
        app.buttons["New Folder"].click()
        let name = app.dialogs.textFields.firstMatch.exists ? app.dialogs.textFields.firstMatch
                                                          : app.sheets.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("First folder")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.outlines.staticTexts["First folder"].waitForExistence(timeout: 5))
        XCTAssertTrue(sidebarSearch.exists)
    }

    func testCancellingFirstVoiceCaptureKeepsWelcomeWithoutSidebar() {
        launch()
        XCTAssertEqual(app.outlines.count, 0)
        app.buttons["New Voice Note"].click()
        XCTAssertTrue(quickVoice.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quickVoice.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.outlines.count, 0)
        XCTAssertTrue(app.buttons["New Note"].exists)
    }

    // MARK: - Chrome

    func testTheWindowHasNoProfileEllipsisOrToolbarCompose() {
        launch(["-seedLibrary"])
        XCTAssertTrue(newNote.waitForExistence(timeout: 10), "New Note lives in the sidebar")
        XCTAssertTrue(newVoice.exists, "New Voice Note lives in the sidebar")
        XCTAssertFalse(element("mac-new-note-button").exists, "no compose button in the toolbar")
        XCTAssertFalse(element("mac-profile").exists, "no avatar")
        XCTAssertFalse(element("mac-library-more").exists, "no Select Notes ellipsis")
        XCTAssertFalse(app.buttons["Quick Voice"].exists)
        XCTAssertTrue(sidebarSearch.exists, "search lives at the foot of the sidebar")
        XCTAssertFalse(app.buttons["Toggle Sidebar"].exists, "the sidebar has no hide/show control")
        app.typeKey("s", modifierFlags: [.control, .command])
        XCTAssertTrue(newNote.isHittable, "the sidebar stays visible after the old toggle shortcut")
        XCTAssertTrue(sidebarSearch.isHittable)
    }

    func testClickingComposeCreatesATypedNoteStraightAway() {
        launch(["-seedLibrary"])
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a new note opens with no menu in between")
        XCTAssertFalse(quickVoice.exists, "a new note never starts voice")
    }

    func testNewVoiceNoteFromTheSidebarOpensQuickVoice() {
        launch(["-seedLibrary"])
        XCTAssertTrue(newVoice.waitForExistence(timeout: 10))
        newVoice.click()
        XCTAssertTrue(quickVoice.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quickVoice.waitForNonExistence(timeout: 5), "Escape cancels Quick Voice")
    }

    func testKeyboardCreatesBothKindsOfNote() {
        launch(["-seedLibrary"])
        XCTAssertTrue(newNote.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "⌘N creates a typed note")

        app.typeKey("r", modifierFlags: [.command, .shift])
        XCTAssertTrue(quickVoice.waitForExistence(timeout: 5), "⇧⌘R opens Quick Voice")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quickVoice.waitForNonExistence(timeout: 5))
    }

    func testTheFileMenuOffersNewNoteVoiceNoteAndFolder() {
        launch(["-seedLibrary"])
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

        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(newNote.isHittable, "the fixed sidebar stays available inside a folder")
        XCTAssertTrue(app.staticTexts["3 notes"].exists)
        let yellowstone = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch
        XCTAssertTrue(yellowstone.exists)
        yellowstone.click()

        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the note opens in the same workspace")
        XCTAssertTrue(app.buttons["Back to Learning"].exists, "Back to Learning")
        app.buttons["Back to Learning"].click()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows.count, 1, "nothing opened another window")
    }

    func testNewNoteInAFolderStaysInThatFolder() {
        launch(["-seedLibrary"])
        let work = app.outlines.staticTexts["Work"].firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 10))
        // The newest seeded note already belongs to Work. Select another folder first:
        // clicking an already-selected native List row does not change its selection.
        app.outlines.staticTexts["Learning"].firstMatch.click()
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
        XCTAssertTrue(app.staticTexts["No notes in Trips yet"].waitForExistence(timeout: 5))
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

    @MainActor
    func testSaveFailureBannerRetryPreservesTheEditedTitle() {
        app.launchArguments += ["-seedLibrary", "-failNextEditorSaveForTests"]
        app.launch(); app.activate()
        if !app.windows.firstMatch.waitForExistence(timeout: 8) {
            app.typeKey("n", modifierFlags: .command)
        }
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        let learning = app.outlines.staticTexts["Learning"].firstMatch
        XCTAssertTrue(learning.waitForExistence(timeout: 5)); learning.click()
        let original = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 5)); original.click()
        let title = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Title'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10)); title.click()
        app.typeKey("a", modifierFlags: .command)
        title.typeText(" M3 Retry ")
        let retry = app.buttons["Retry"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 8), "Injected failure must show the production Retry banner")
        XCTAssertEqual(title.value as? String, " M3 Retry ")
        retry.click()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5))
        app.buttons["Back to Learning"].click()
        let saved = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'M3 Retry'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5)); saved.click()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, " M3 Retry ")
    }

    func testTheStyleChooserShowsAllThreeTextStyles() {
        launch(["-seedLibrary"])
        app.outlines.staticTexts["Learning"].firstMatch.click()
        let note = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.click()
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
        let result = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac-search-result-")).firstMatch
        XCTAssertTrue(result.exists)
        result.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Back to Learning"].exists, "the note opened inside Learning")
    }

    /// Mac Settings mirrors the iPhone's (changed 2026-10-19): the optional name at the top, and no
    /// device housekeeping in the page — Forget This Mac is in the app menu.
    func testSettingsMatchesTheIPhoneAndKeepsForgetThisMacInTheMenu() {
        launch(["-seedLibrary"])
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

final class MacFolderPersistenceUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() { continueAfterFailure = false; app = XCUIApplication() }
    override func tearDown() { app.terminate() }

    private func launch(_ operation: String) {
        app.launchArguments = ["-inMemoryStore", "-seedLibrary", "-ApplePersistenceIgnoreState", "YES",
                               "-failFolderWrites", operation]
        app.launch(); app.activate()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.outlines.staticTexts["Learning"].waitForExistence(timeout: 5))
    }
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func retry() {
        let button = app.buttons["retry-note-save"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "a failed folder write must be actionable")
        button.click()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }
    private var standaloneYellowstone: XCUIElement {
        app.outlines.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'mac-note-' AND value BEGINSWITH 'Yellowstone notes'"
        )).firstMatch
    }
    private var nameField: XCUIElement {
        app.dialogs.textFields.firstMatch.exists ? app.dialogs.textFields.firstMatch : app.sheets.textFields.firstMatch
    }

    func testCreateFailureRetriesBeforeOpeningFolder() {
        launch("create")
        element("mac-new-folder").click()
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.typeText("Trips"); app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons["retry-note-save"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.outlines.staticTexts["Trips"].exists)
        retry()
        XCTAssertTrue(app.outlines.staticTexts["Trips"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No notes in Trips yet"].exists)
    }

    func testRenameFailurePreservesNameUntilRetry() {
        launch("rename")
        app.outlines.staticTexts["Learning"].rightClick()
        app.menuItems["Rename…"].click()
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.click(); app.typeKey("a", modifierFlags: .command); nameField.typeText("Study")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons["retry-note-save"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.outlines.staticTexts["Learning"].exists)
        XCTAssertFalse(app.outlines.staticTexts["Study"].exists)
        retry()
        XCTAssertTrue(app.outlines.staticTexts["Study"].waitForExistence(timeout: 5))
    }

    func testDeleteFailureRetainsFolderAndRetryPreservesNotes() {
        launch("delete")
        app.outlines.staticTexts["Learning"].click()
        app.outlines.staticTexts["Learning"].rightClick()
        app.menuItems["Delete Folder…"].click()
        XCTAssertEqual(app.buttons["action-button-1"].label, "Delete Folder")
        app.buttons["action-button-1"].click()
        XCTAssertTrue(app.buttons["retry-note-save"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.outlines.staticTexts["Learning"].exists)
        retry()
        XCTAssertTrue(app.outlines.staticTexts["Learning"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(standaloneYellowstone.waitForExistence(timeout: 5), app.debugDescription)
        standaloneYellowstone.click()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["mac-note-title"].value as? String, "Yellowstone notes")
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").contains("I visited in January"))
    }

    func testMoveFailureKeepsMembershipUntilRetry() {
        launch("move")
        app.outlines.staticTexts["Learning"].click()
        let note = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Yellowstone notes'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.rightClick()
        app.menuItems["Move to"].hover()
        app.menuItems["Notes (No Folder)"].click()
        XCTAssertTrue(app.buttons["retry-note-save"].waitForExistence(timeout: 5))
        XCTAssertFalse(standaloneYellowstone.exists)
        retry()
        XCTAssertTrue(standaloneYellowstone.waitForExistence(timeout: 5), app.debugDescription)
        standaloneYellowstone.click()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["mac-note-title"].value as? String, "Yellowstone notes")
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").contains("I visited in January"))
    }
}
