import AppKit
import Foundation
import ApplicationServices
import SwiftData
import SwiftUI
import Testing
@testable import AsToldMac

/// The Mac's two-panel navigation: folders open in the workspace, notes open in the same workspace
/// with a way back, and every window moves on its own.
@MainActor
@Suite
struct MacNavigationTests {
    private let folder = UUID()
    private let other = UUID()
    private let note = UUID()

    @Test
    func aFreshWindowShowsTheEmptyWorkspace() {
        let nav = MacNavigation()
        #expect(nav.destination == .empty)
        #expect(nav.activeFolderID == nil)
        #expect(!nav.canGoBack)
    }

    @Test
    func selectingAFolderOpensItsListNotANote() {
        let nav = MacNavigation()
        nav.select([.folder(folder)])
        #expect(nav.destination == .folder(folder))
        #expect(nav.activeFolderID == folder)
        #expect(nav.openNoteID == nil)
    }

    @Test
    func aNoteOpensInsideItsFolderAndBackReturnsToTheList() {
        let nav = MacNavigation()
        nav.showFolder(folder)
        nav.openNoteInActiveFolder(note)
        #expect(nav.destination == .note(note, parent: .folder(folder)))
        #expect(nav.activeFolderID == folder, "the folder stays selected while its note is open")
        #expect(nav.canGoBack)

        nav.back()
        #expect(nav.destination == .folder(folder))
        #expect(nav.lastOpenedInFolder[folder] == note, "the list lands on the note you came from")
    }

    @Test
    func aStandaloneNoteHasNowhereToGoBackTo() {
        let nav = MacNavigation()
        nav.select([.note(note)])
        #expect(nav.destination == .note(note, parent: .none))
        #expect(!nav.canGoBack)
        nav.back()
        #expect(nav.destination == .note(note, parent: .none))
    }

    @Test
    func aNewNoteBelongsToTheOpenFolder() {
        let nav = MacNavigation()
        nav.showFolder(folder)
        #expect(nav.activeFolderID == folder)
        nav.noteCreated(note, projectID: folder)
        #expect(nav.destination == .note(note, parent: .folder(folder)))

        let plain = MacNavigation()
        plain.showCalendar()
        #expect(plain.activeFolderID == nil, "outside a folder, a new note is standalone")
        plain.noteCreated(note, projectID: nil)
        #expect(plain.destination == .note(note, parent: .none))
        #expect(plain.sidebarSelection == [.note(note)])
    }

    @Test
    func aNewFolderOpensItsEmptyList() {
        let nav = MacNavigation()
        nav.select([.note(note)])
        nav.folderCreated(folder)
        #expect(nav.destination == .folder(folder))
    }

    @Test
    func searchCoversTheWorkspaceAndClearingItRestoresIt() {
        let nav = MacNavigation()
        nav.showFolder(folder)
        nav.openNoteInActiveFolder(note)
        nav.searchQuery = "winter"
        #expect(nav.destination == .search)
        nav.searchQuery = "   "
        #expect(nav.destination == .note(note, parent: .folder(folder)), "a blank query is not a search")
        nav.endSearch()
        #expect(nav.destination == .note(note, parent: .folder(folder)))
        #expect(nav.activeFolderID == folder, "cancelling search never changes the selected folder")
    }

    @Test
    func aSearchResultOpensWhereTheNoteLives() {
        let nav = MacNavigation()
        nav.showFolder(other)
        nav.searchQuery = "winter"
        nav.openNote(note, projectID: folder)
        #expect(nav.searchQuery.isEmpty)
        #expect(nav.destination == .note(note, parent: .folder(folder)))
    }

    @Test
    func aNoteFromTheCalendarGoesBackToTheSameDay() {
        let nav = MacNavigation()
        nav.showCalendar()
        let day = Calendar.current.date(byAdding: .day, value: -3, to: nav.calendarDay)!
        nav.calendarDay = day
        nav.openNoteFromCalendar(note)
        #expect(nav.destination == .note(note, parent: .calendar))
        nav.back()
        #expect(nav.destination == .calendar)
        #expect(nav.calendarDay == day)
    }

    @Test
    func deletingTheOpenFolderKeepsTheOpenNoteAsAStandaloneNote() {
        let nav = MacNavigation()
        nav.showFolder(folder)
        nav.openNoteInActiveFolder(note)
        nav.folderDeleted(folder)
        #expect(nav.destination == .note(note, parent: .none))

        let listing = MacNavigation()
        listing.showFolder(folder)
        listing.folderDeleted(folder)
        #expect(listing.destination == .empty)
    }

    @Test
    func aRemovedNoteLeavesTheWorkspace() {
        let nav = MacNavigation()
        nav.showFolder(folder)
        nav.openNoteInActiveFolder(note)
        nav.noteRemoved(note)
        #expect(nav.destination == .folder(folder))
        #expect(nav.lastOpenedInFolder[folder] == nil)
    }

    @Test
    func movingTheOpenNoteFollowsItToItsNewPlace() {
        let nav = MacNavigation()
        nav.showFolder(folder)
        nav.openNoteInActiveFolder(note)
        nav.noteMoved(note, to: other)
        #expect(nav.destination == .note(note, parent: .folder(other)))
        nav.noteMoved(note, to: nil)
        #expect(nav.destination == .note(note, parent: .none))
    }

    @Test
    func windowsNavigateIndependently() {
        let first = MacNavigation()
        let second = MacNavigation(target: .folder(other), projectOf: { _ in nil })
        first.showFolder(folder)
        #expect(second.destination == .folder(other))

        let noteWindow = MacNavigation(target: .note(note), projectOf: { _ in folder })
        #expect(noteWindow.destination == .note(note, parent: .folder(folder)))
        #expect(first.destination == .folder(folder))
    }

    @Test
    func multiSelectionShowsNoSingleDestination() {
        let nav = MacNavigation()
        nav.select([.note(note), .note(UUID())])
        #expect(nav.primarySelection == nil)
        #expect(nav.openNoteID == nil)
        #expect(nav.destination == .empty)
    }
}

/// One writing window per note: a second window waits rather than saving over the first.
@MainActor
@Suite(.serialized)
struct MacEditorClaimsTests {
    @Test
    func aSecondEditorCannotWriteANoteAlreadyOpen() {
        let claims = MacEditorClaims()
        let note = UUID(), first = UUID(), second = UUID()
        #expect(claims.claim(note, token: first, window: nil))
        #expect(!claims.claim(note, token: second, window: nil))
        #expect(claims.isClaimedElsewhere(note, token: second))
        #expect(!claims.isClaimedElsewhere(note, token: first))
    }

    @Test
    func releasingLetsTheWaitingEditorWrite() {
        let claims = MacEditorClaims()
        let note = UUID(), first = UUID(), second = UUID()
        claims.claim(note, token: first, window: nil)
        claims.release(note, token: second)
        #expect(claims.isClaimedElsewhere(note, token: second), "only the holder can release")
        claims.release(note, token: first)
        #expect(!claims.isClaimedElsewhere(note, token: second))
        #expect(claims.claim(note, token: second, window: nil))
    }

    @Test
    func differentNotesDoNotBlockEachOther() {
        let claims = MacEditorClaims()
        #expect(claims.claim(UUID(), token: UUID(), window: nil))
        #expect(claims.claim(UUID(), token: UUID(), window: nil))
    }

    @Test
    func aClosedWindowNoLongerHoldsTheNote() {
        let claims = MacEditorClaims()
        let note = UUID(), first = UUID(), second = UUID()
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 10, height: 10),
                              styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        claims.claim(note, token: first, window: window)
        #expect(!window.isVisible)
        #expect(claims.claim(note, token: second, window: nil),
                "an editor whose window is gone cannot block the note")
    }
}

/// How notes read in Mac lists.
@Suite
struct MacNoteSummaryTests {
    @MainActor
    @Test
    func anUntitledNoteUsesItsFirstLineWithoutMarkers() {
        let note = Note(title: nil, body: "# Packing\n- boots\n- [ ] gloves")
        let summary = MacNoteSummary(note)
        #expect(summary.title == "Packing")
        #expect(summary.excerpt?.contains("#") == false)
        #expect(summary.excerpt?.contains("[ ]") == false)
    }

    @MainActor
    @Test
    func anEmptyNoteReadsAsNewNote() {
        #expect(MacNoteSummary(Note(title: nil, body: "")).title == "New Note")
    }

    @Test
    func datesAreShortAndRelative() {
        let cal = Calendar(identifier: .gregorian)
        let now = cal.date(from: DateComponents(year: 2026, month: 10, day: 17, hour: 12))!
        let lastYear = cal.date(from: DateComponents(year: 2025, month: 3, day: 2))!
        #expect(MacNoteDates.short(lastYear, now: now, calendar: cal).contains("2025"))
        let earlier = cal.date(byAdding: .day, value: -20, to: now)!
        #expect(!MacNoteDates.short(earlier, now: now, calendar: cal).contains("2026"))
    }
}

/// LA-002 on the Mac's configuration: device authentication, never a chosen code.
@MainActor
struct MacAppLockConfigurationTests {
    fileprivate struct Device: Authenticating {
        let result: Bool
        func authenticate(reason: String) async -> Bool { result }
    }

    fileprivate final class MemorySecurity: AppLockSecurityStoring, @unchecked Sendable {
        private var record = AppLockSecurityRecord()
        func load() -> AppLockSecurityRecord { record }
        func save(_ record: AppLockSecurityRecord) { self.record = record }
    }

    fileprivate final class NoCode: PasscodeStoring, @unchecked Sendable {
        func hasPasscode() -> Bool { false }
        func set(_ code: String) -> Bool { false }
        func matches(_ code: String) -> Bool { false }
        func clear() {}
    }

    @Test func touchIDOrPasswordSuccessUnlocks() async {
        let lock = AppLockModel(enabled: true, authenticator: Device(result: true), passcodes: NoCode(), security: MemorySecurity())
        #expect(lock.contentIsProtected)
        await lock.didBecomeActive()
        #expect(lock.phase == .unlocked)
        #expect(!lock.contentIsProtected)
    }

    @Test func aFailedOrCancelledPromptKeepsTheLibraryProtected() async {
        let lock = AppLockModel(enabled: true, authenticator: Device(result: false), passcodes: NoCode(), security: MemorySecurity())
        await lock.didBecomeActive()
        #expect(lock.phase == .locked)
        #expect(lock.contentIsProtected)
        #expect(lock.enabled)
    }

    @Test func settingsCanStillTurnTheLockOnAndOffFromAnUnlockedSession() async {
        let lock = AppLockModel(enabled: false, authenticator: Device(result: true), passcodes: NoCode(), security: MemorySecurity())
        #expect(await lock.enable())
        #expect(lock.enabled)
        lock.disable()
        #expect(!lock.enabled)
    }
}

/// LA-007 on the Mac: what a window exposes while the library is protected.
@MainActor
struct MacLockIsolationTests {
    private struct SecretBody: NSViewRepresentable {
        func makeNSView(context: Context) -> NSTextView {
            let view = NSTextView()
            view.string = "secret-body"
            return view
        }
        func updateNSView(_ view: NSTextView, context: Context) {}
    }

    private struct Content: View {
        var isProtected: Bool
        var body: some View {
            HStack {
                Text("secret-title")
                SecretBody().frame(width: 200, height: 100)
                List { Text("secret-row") }
                    .absentBehindLock(isProtected)
                    .frame(width: 200, height: 100)
                ScrollView { Text("secret-scrolled") }.frame(width: 100, height: 100)
                TextField("", text: .constant("secret-field")).frame(width: 100)
            }
            .protectedBehindLock(isProtected)
        }
    }

    private func window(_ isProtected: Bool) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Content(isProtected: isProtected))
        window.makeKeyAndOrderFront(nil)
        return window
    }

    private func settle() async { try? await Task.sleep(for: .milliseconds(400)) }

    private func exposedText(_ element: Any, depth: Int = 0) -> [String] {
        guard depth < 40, let node = element as? NSObject else { return [] }
        var found: [String] = []
        // Native list rows are accessibility nodes without every getter; asking anyway traps,
        // and their cells are only published through the older attribute API.
        func read(_ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        func attribute(_ name: NSAccessibility.Attribute) -> Any? {
            guard node.responds(to: #selector(NSObject.accessibilityAttributeValue(_:))) else { return nil }
            return node.accessibilityAttributeValue(name)
        }
        found += [read("accessibilityLabel"), read("accessibilityValue"), attribute(.title),
                  attribute(.description), attribute(.value)].compactMap { $0 as? String }
        let children = (read("accessibilityChildren") as? [Any] ?? []) + (attribute(.children) as? [Any] ?? [])
        for child in children { found += exposedText(child, depth: depth + 1) }
        return found
    }

    /// SwiftUI builds no accessibility nodes until a client asks, so this asks for them.
    private func turnOnAccessibilityClient() {
        let application = AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier)
        AXUIElementSetAttributeValue(application, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    @Test func protectedContentLeavesTheAccessibilityTree() async throws {
        turnOnAccessibilityClient()
        let open = window(false)
        defer { open.close() }
        await settle()
        let visible = exposedText(try #require(open.contentView)).joined(separator: "|")
        #expect(visible.contains("secret-title"), "the walker must be able to see open content: \(visible)")
        #expect(visible.contains("secret-body"), "the walker must be able to see open content: \(visible)")
        #expect(visible.contains("secret-row"), "the walker must be able to see open content: \(visible)")
        #expect(visible.contains("secret-scrolled"), "the walker must be able to see open content: \(visible)")
        #expect(visible.contains("secret-field"), "the walker must be able to see open content: \(visible)")

        let locked = window(true)
        defer { locked.close() }
        await settle()
        let hidden = exposedText(try #require(locked.contentView)).joined(separator: "|")
        #expect(!hidden.contains("secret-title"))
        #expect(!hidden.contains("secret-body"))
        #expect(!hidden.contains("secret-row"))
        #expect(!hidden.contains("secret-scrolled"))
        #expect(!hidden.contains("secret-field"))
    }

    @Test func theRealSidebarExposesNoNoteTitleWhileLocked() async throws {
        turnOnAccessibilityClient()
        let container = try ModelContainer(
            for: Note.self, Project.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        container.mainContext.insert(Note(title: "secret-sidebar-note", body: "words"))
        try container.mainContext.save()

        func sidebarWindow(lockEnabled: Bool) -> NSWindow {
            let lock = AppLockModel(enabled: lockEnabled,
                                    authenticator: MacAppLockConfigurationTests.Device(result: false),
                                    passcodes: MacAppLockConfigurationTests.NoCode(),
                                    security: MacAppLockConfigurationTests.MemorySecurity())
            let sidebar = MacSidebarView(navigation: MacNavigation(),
                                         onNewFolder: {}, onNewNote: { _ in }, onDeleteNotes: { _ in })
                .environment(FolderMutations())
                .environment(lock)
                .modelContainer(container)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 500),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: sidebar)
            window.makeKeyAndOrderFront(nil)
            return window
        }

        let open = sidebarWindow(lockEnabled: false)
        defer { open.close() }
        await settle()
        let visible = exposedText(try #require(open.contentView)).joined(separator: "|")
        #expect(visible.contains("secret-sidebar-note"), "the walker must see the open sidebar: \(visible)")

        let locked = sidebarWindow(lockEnabled: true)
        defer { locked.close() }
        await settle()
        let hidden = exposedText(try #require(locked.contentView)).joined(separator: "|")
        #expect(!hidden.contains("secret-sidebar-note"))
    }

    @Test func aLockTakesFocusFromTheEditorInEveryWindow() async {
        func focusedWindow() -> (NSWindow, NSTextView) {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
            window.contentView = editor
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(editor)
            return (window, editor)
        }
        let (first, firstEditor) = focusedWindow()
        let (second, secondEditor) = focusedWindow()
        defer { first.close(); second.close() }
        #expect(first.firstResponder === firstEditor)
        MacLockIsolation.apply(isProtected: true, to: first)
        MacLockIsolation.apply(isProtected: true, to: second)
        #expect(first.firstResponder !== firstEditor)
        #expect(second.firstResponder !== secondEditor)
    }

    @Test func anOpenSheetIsHiddenWhileLockedAndComesBack() async throws {
        let parent = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.makeKeyAndOrderFront(nil)
        defer { parent.close() }
        let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                             styleMask: [.titled], backing: .buffered, defer: false)
        sheet.isReleasedWhenClosed = false
        sheet.contentView = NSView()
        parent.beginSheet(sheet, completionHandler: nil)
        await settle()
        #expect(parent.sheets.contains(sheet))

        MacLockIsolation.apply(isProtected: true, to: parent)
        let sheetContent = try #require(sheet.contentView)
        #expect(sheetContent.isHidden)
        #expect(sheet.alphaValue == 0)
        #expect(sheet.ignoresMouseEvents)

        MacLockIsolation.apply(isProtected: false, to: parent)
        #expect(!sheetContent.isHidden)
        #expect(sheet.alphaValue == 1)
        #expect(!sheet.ignoresMouseEvents)
        parent.endSheet(sheet)
    }
}
