import AppKit
import Foundation
import SwiftData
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
