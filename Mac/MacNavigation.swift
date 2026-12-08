import Foundation
import Observation

/// A row in the Mac sidebar. Folders and standalone notes are rows of the list; Calendar and Settings
/// are the two destinations pinned under it.
enum MacSidebarItem: Hashable {
    case folder(UUID)
    case note(UUID)
    case calendar
    case settings
    case recentlyDeleted
}

/// What a second Mac window opens on. Codable so the system can restore the window.
enum MacWindowTarget: Hashable, Codable {
    case folder(UUID)
    case note(UUID)
}

/// Where an open note was opened from — and so where Back goes.
enum MacNoteParent: Equatable {
    case folder(UUID)
    case calendar
    /// A standalone note, opened from the sidebar. Nothing to go back to.
    case none
}

/// The one thing the right-hand workspace shows.
enum MacDestination: Equatable {
    case empty
    case folder(UUID)
    case note(UUID, parent: MacNoteParent)
    case calendar
    case settings
    case search
    case recentlyDeleted
}

/// One window's navigation: sidebar selection, the open note, search, and the calendar's place.
///
/// Two panels only. A folder opens its notes in the workspace — never nested under it in the sidebar —
/// and a note opens in that same workspace with a way back. Every window owns one of these, so a
/// second window can sit on another folder or note without moving the first.
@MainActor
@Observable
final class MacNavigation {
    /// The sidebar list's selection. More than one row is a multi-selection for Delete / Move.
    private(set) var sidebarSelection: Set<MacSidebarItem> = []
    /// The note in the editor, if one is open.
    private(set) var openNoteID: UUID?
    var searchQuery = ""
    var isSearchPresented = false

    var calendarMonth: Date
    var calendarDay: Date
    private(set) var calendarBasis: Calendar
    private(set) var calendarNow: Date

    /// The last note opened from each folder, so returning to the folder lands on it.
    private(set) var lastOpenedInFolder: [UUID: UUID] = [:]

    init(now: Date = AppClock.now, calendar: Calendar = .current) {
        calendarBasis = calendar
        calendarNow = now
        calendarMonth = now
        calendarDay = calendar.startOfDay(for: now)
    }

    convenience init(target: MacWindowTarget?, projectOf: (UUID) -> UUID?) {
        self.init()
        switch target {
        case .folder(let id): showFolder(id)
        case .note(let id): openNote(id, projectID: projectOf(id))
        case nil: break
        }
    }

    // MARK: - Derived

    /// The single selected sidebar row, when exactly one is selected.
    var primarySelection: MacSidebarItem? {
        sidebarSelection.count == 1 ? sidebarSelection.first : nil
    }

    /// The folder showing in the workspace (its list, or one of its notes). New notes go here.
    var activeFolderID: UUID? {
        if case .folder(let id) = primarySelection { return id }
        return nil
    }

    var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var destination: MacDestination {
        if isSearching { return .search }
        if let openNoteID {
            switch primarySelection {
            case .folder(let id): return .note(openNoteID, parent: .folder(id))
            case .calendar: return .note(openNoteID, parent: .calendar)
            default: return .note(openNoteID, parent: .none)
            }
        }
        switch primarySelection {
        case .folder(let id): return .folder(id)
        case .calendar: return .calendar
        case .settings: return .settings
        case .recentlyDeleted: return .recentlyDeleted
        case .note, nil: return .empty
        }
    }

    // MARK: - Moves

    /// The sidebar list changed its selection (a click, the arrow keys, ⌘-click).
    func select(_ items: Set<MacSidebarItem>) {
        guard items != sidebarSelection else { return }
        sidebarSelection = items
        endSearch()
        if items.count == 1, case .note(let id) = items.first {
            openNoteID = id
        } else {
            openNoteID = nil
        }
    }

    func showFolder(_ id: UUID) {
        sidebarSelection = [.folder(id)]
        openNoteID = nil
        endSearch()
    }

    func showCalendar() {
        sidebarSelection = [.calendar]
        openNoteID = nil
        endSearch()
    }

    func refreshCalendarDate(now: Date, calendar: Calendar) {
        if calendarBasis != calendar {
            calendarDay = CalendarVisit.rebased(calendarDay, from: calendarBasis, to: calendar)
            calendarMonth = CalendarVisit.rebased(calendarMonth, from: calendarBasis, to: calendar)
            calendarBasis = calendar
        }
        calendarNow = now
    }

    func stepCalendar(_ delta: Int, now: Date = AppClock.now, calendar: Calendar = .current) {
        let next = CalendarVisit.stepped(delta, month: calendarMonth, now: now, calendar: calendar)
        calendarMonth = next.month
        calendarDay = next.day
    }

    func showToday(now: Date = AppClock.now, calendar: Calendar = .current) {
        calendarMonth = MonthMath.startOfMonth(for: now, calendar: calendar)
        calendarDay = calendar.startOfDay(for: now)
    }

    func showRecentlyDeleted() {
        sidebarSelection = [.recentlyDeleted]
        openNoteID = nil
        endSearch()
    }

    func showSettings() {
        sidebarSelection = [.settings]
        openNoteID = nil
        endSearch()
    }

    /// Opens a note in the place it lives: inside its folder, or as a standalone row.
    func openNote(_ id: UUID, projectID: UUID?) {
        if let projectID {
            sidebarSelection = [.folder(projectID)]
            lastOpenedInFolder[projectID] = id
        } else {
            sidebarSelection = [.note(id)]
        }
        openNoteID = id
        endSearch()
    }

    /// Opens a note from the folder showing now, keeping the folder selected.
    func openNoteInActiveFolder(_ id: UUID) {
        if let folder = activeFolderID { lastOpenedInFolder[folder] = id }
        openNoteID = id
        endSearch()
    }

    /// Opens a note from the calendar. Back returns to the same day.
    func openNoteFromCalendar(_ id: UUID) {
        sidebarSelection = [.calendar]
        openNoteID = id
        endSearch()
    }

    /// Back from a note to the list it came from. Does nothing for a standalone note.
    func back() {
        guard case .note(_, let parent) = destination, parent != .none else { return }
        openNoteID = nil
    }

    var canGoBack: Bool {
        if case .note(_, let parent) = destination { return parent != .none }
        return false
    }

    // MARK: - Library changes

    /// A note was created. A note in a folder opens inside that folder.
    func noteCreated(_ id: UUID, projectID: UUID?) {
        openNote(id, projectID: projectID)
    }

    /// A folder was created: it is selected and its (empty) list opens.
    func folderCreated(_ id: UUID) {
        showFolder(id)
    }

    /// A folder was deleted. Its notes became standalone; this window leaves the folder.
    func folderDeleted(_ id: UUID) {
        lastOpenedInFolder[id] = nil
        guard sidebarSelection.contains(.folder(id)) else { return }
        sidebarSelection.remove(.folder(id))
        if sidebarSelection.isEmpty, let openNoteID {
            // The open note now lives among the standalone notes.
            sidebarSelection = [.note(openNoteID)]
        }
    }

    /// A note left the library (deleted, or discarded as an empty draft).
    func noteRemoved(_ id: UUID) {
        sidebarSelection.remove(.note(id))
        for (folder, last) in lastOpenedInFolder where last == id { lastOpenedInFolder[folder] = nil }
        if openNoteID == id { openNoteID = nil }
    }

    /// A note moved between a folder and the standalone notes while it was open here.
    func noteMoved(_ id: UUID, to projectID: UUID?) {
        guard openNoteID == id else {
            sidebarSelection.remove(.note(id))
            return
        }
        guard primarySelection != .calendar else { return }
        if let projectID {
            sidebarSelection = [.folder(projectID)]
            lastOpenedInFolder[projectID] = id
        } else {
            sidebarSelection = [.note(id)]
        }
    }

    /// Clearing the search returns to whatever the workspace showed before it.
    func endSearch() {
        searchQuery = ""
        isSearchPresented = false
    }
}
