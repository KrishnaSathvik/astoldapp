import AppKit
import SwiftUI
import SwiftData

/// The right-hand workspace: one destination at a time — a folder's notes, a note, the calendar,
/// search results, or Settings. Never a second navigation column.
struct MacWorkspaceView: View {
    @Bindable var navigation: MacNavigation
    var onNewNote: (UUID?) -> Void
    var onDeleteNotes: ([Note]) -> Void
    /// The note under the editor was discarded or removed; the window should forget it.
    var onNoteGone: (UUID) -> Void
    var onNewVoiceNote: () -> Void = {}
    var onNewFolder: () -> Void = {}

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: [SortDescriptor(\Note.updatedAt, order: .reverse)])
    private var notes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    var body: some View {
        Group {
            switch navigation.destination {
            case .search:
                MacSearchPane(navigation: navigation)
            case .calendar:
                MacCalendarPane(navigation: navigation)
            case .settings:
                MacSettingsPane()
            case .recentlyDeleted:
                MacRecentlyDeletedView()
            case .folder(let id):
                if let project = projects.first(where: { $0.id == id && $0.isUserVisible }) {
                    MacFolderView(project: project, navigation: navigation,
                                  onNewNote: onNewNote, onDeleteNotes: onDeleteNotes)
                        .id(project.id)
                } else {
                    restingWorkspace(newNoteIn: nil)
                }
            case .note(let id, _):
                if let note = notes.first(where: { $0.id == id }) {
                    MacNoteEditorView(note: note, backTitle: backTitle,
                                      onBack: { navigation.back() },
                                      onDeleteNote: { onDeleteNotes([$0]) })
                        .id(note.id)
                } else {
                    restingWorkspace(newNoteIn: navigation.activeFolderID)
                        .onAppear { onNoteGone(id) }
                }
            case .empty:
                restingWorkspace(newNoteIn: nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas)
        .accessibilityElement(children: .contain)
    }

    /// The start cards are for a library with nothing in it yet. Once a note exists, the window
    /// opens that newest note instead of leaving this blank.
    @ViewBuilder
    private func restingWorkspace(newNoteIn projectID: UUID?) -> some View {
        if userVisibleNotes(notes).isEmpty {
            MacEmptyWorkspace(onNewNote: { onNewNote(projectID) },
                              onNewVoiceNote: onNewVoiceNote,
                              onNewFolder: onNewFolder)
        } else {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("mac-workspace-ready")
        }
    }

    /// Where Back goes from the open note: its folder, or the calendar. A standalone note has no list.
    private var backTitle: String? {
        guard case .note(_, let parent) = navigation.destination else { return nil }
        switch parent {
        case .folder(let id): return projects.first { $0.id == id }?.displayName ?? "Folder"
        case .calendar: return "Calendar"
        case .none: return nil
        }
    }
}

/// A library that has no notes yet. Shown on open, and only then — not once notes exist.
private struct MacEmptyWorkspace: View {
    var onNewNote: () -> Void
    var onNewVoiceNote: () -> Void
    var onNewFolder: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: DSSpacing.s6) {
                    VStack(spacing: DSSpacing.s2) {
                        FeatherMark(size: 34)
                        Text("Write it. Say it. Keep it.")
                            .font(.system(size: 22, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                            .foregroundStyle(Color.ds.textPrimary)
                        Text("Write a note, record a thought, or create a folder.")
                            .font(.body)
                            .foregroundStyle(Color.ds.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 220), spacing: DSSpacing.s3)],
                              spacing: DSSpacing.s3) {
                        MacActionCard(symbol: "square.and.pencil", tint: MacTint.compose,
                                      title: "New Note", detail: "Type a thought. It saves as you write.",
                                      shortcut: "⌘N", identifier: "mac-start-note", action: onNewNote)
                        if MacTranscriptionConfig.isVoiceAvailable {
                            MacActionCard(symbol: "mic.fill", tint: MacTint.voice,
                                          title: "New Voice Note", detail: "Say it. Your words become a note.",
                                          shortcut: "⇧⌘R", identifier: "mac-start-voice", action: onNewVoiceNote)
                        }
                        MacActionCard(symbol: "folder.badge.plus", tint: MacTint.compose,
                                      title: "New Folder", detail: "Keep related notes together.",
                                      shortcut: "⇧⌘N", identifier: "mac-start-folder", action: onNewFolder)
                    }
                    .frame(maxWidth: 700)
                }
                .padding(DSSpacing.s8)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .accessibilityIdentifier("mac-empty-workspace")
        }
    }
}

// MARK: - Calendar

/// The calendar in the workspace: a comfortably sized month, and the selected day's notes under it.
/// The month and day live on the window's navigation, so coming back from a note lands on the same day.
struct MacCalendarPane: View {
    @Bindable var navigation: MacNavigation
    var dateSource = CalendarDateSource()
    private var calendar: Calendar { navigation.calendarBasis }
    private var now: Date { navigation.calendarNow }

    var body: some View {
        CalendarMonthQuery(month: navigation.calendarMonth, calendar: calendar) { notes, counts in
            MacCalendarLayout(navigation: navigation, noteCounts: counts,
                              dayNotes: notes.filter { calendar.isDate($0.createdAt, inSameDayAs: navigation.calendarDay) },
                              calendar: calendar, now: now)
        }
        .calendarDateUpdates {
            navigation.refreshCalendarDate(now: dateSource.now(), calendar: dateSource.calendar())
        }
    }
}

private struct MacCalendarLayout: View {
    @Bindable var navigation: MacNavigation
    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    let noteCounts: [Date: Int]
    let dayNotes: [Note]
    let calendar: Calendar
    let now: Date

    @State private var headerHeight: CGFloat = 0

    /// A month needs a real minimum height: 44 points per week, plus weekday labels.
    /// In short windows one outer scroll keeps all dates and notes reachable. Taller windows keep
    /// the month visible and let the day's notes scroll independently, as before.
    private var minimumGridHeight: CGFloat {
        let cells = MonthMath.gridCells(for: navigation.calendarMonth, calendar: calendar).count
        return CGFloat((cells + 6) / 7) * 44 + 32
    }

    var body: some View {
        GeometryReader { geometry in
            let padding = geometry.size.width < 640 ? DSSpacing.s6 : MacPage.horizontalPadding
            let minimumMonthHeight = MacPage.topPadding + headerHeight + MacPage.headerSpacing
                + minimumGridHeight + DSSpacing.s5
            let scrollWholePage = geometry.size.height < minimumMonthHeight + 160
            Group {
                if scrollWholePage {
                    ScrollView {
                        VStack(spacing: 0) {
                            monthColumn(gridHeight: minimumGridHeight)
                                .padding(.top, MacPage.topPadding)
                                .padding(.bottom, DSSpacing.s5)
                            separator.frame(height: 1)
                            dayPanel(topPadding: DSSpacing.s5, scrolls: false)
                                .padding(.bottom, DSSpacing.s6)
                        }
                        .padding(.horizontal, padding)
                    }
                    .accessibilityIdentifier("mac-calendar-page-scroll")
                } else {
                    let monthHeight = max(minimumMonthHeight, geometry.size.height / 2)
                    VStack(spacing: 0) {
                        monthColumn(gridHeight: monthHeight - MacPage.topPadding - headerHeight
                                    - MacPage.headerSpacing - DSSpacing.s5)
                            .padding(.top, MacPage.topPadding)
                            .padding(.bottom, DSSpacing.s5)
                            .frame(height: monthHeight, alignment: .top)
                        separator.frame(height: 1)
                        dayPanel(topPadding: DSSpacing.s5, scrolls: true)
                            .frame(maxHeight: .infinity, alignment: .top)
                    }
                    .padding(.horizontal, padding)
                }
            }
        }
        .frame(maxWidth: MacPage.maxWidth)
        .frame(maxWidth: .infinity)
        .background(Color.ds.canvas)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-calendar")
        .calendarRenderEvidence(CalendarRenderEvidence(counts: noteCounts, day: navigation.calendarDay, rows: dayNotes.map(\.id), today: calendar.startOfDay(for: now)))
    }

    private var separator: some View {
        Rectangle().fill(Color.ds.separator)
    }

    private func monthColumn(gridHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: MacPage.headerSpacing) {
            monthHeader
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            MonthGrid(
                month: navigation.calendarMonth,
                noteCounts: noteCounts,
                selectedDay: navigation.calendarDay,
                fillsSpace: true,
                calendar: calendar,
                now: now
            ) { day in
                navigation.calendarDay = calendar.startOfDay(for: day)
            }
            .frame(height: gridHeight)
        }
    }

    private var monthHeader: some View {
        MacPageHeader(title: navigation.calendarMonth.formatted(.dateTime.month(.wide).year()),
                      subtitle: monthSummary) {
            HStack(spacing: DSSpacing.s1) {
                Button { step(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 22, height: 22)
                }
                .help("Previous Month")
                .accessibilityLabel("Previous month")
                Button("Today", action: goToToday)
                    .help("Go to Today")
                Button { step(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 22, height: 22)
                }
                .help("Next Month")
                .accessibilityLabel("Next month")
            }
            .buttonStyle(MacQuietButtonStyle())
            .fixedSize()
        }
    }

    /// The month's line under the title, as a folder's page says how many notes it holds.
    private var monthSummary: String {
        let total = noteCounts.values.reduce(0, +)
        switch total {
        case 0: return "No notes this month"
        case 1: return "1 note this month"
        default: return "\(total) notes this month"
        }
    }

    /// Compact windows use the page scroll; larger windows keep this heading above the note scroll.
    private func dayPanel(topPadding: CGFloat, scrolls: Bool) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            HStack(alignment: .firstTextBaseline) {
                Text(navigation.calendarDay.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.ds.groupTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DSSpacing.s2)
                if !dayNotes.isEmpty {
                    Text(dayNotes.count == 1 ? "1 note" : "\(dayNotes.count) notes")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ds.textSecondary)
                        .fixedSize()
                }
            }
            .padding(.top, topPadding)
            if dayNotes.isEmpty {
                Text("No notes on this day.")
                    .font(.body)
                    .foregroundStyle(Color.ds.textSecondary)
                if scrolls { Spacer(minLength: 0) }
            } else if scrolls {
                ScrollView { dayRows }
                    .scrollIndicators(.automatic)
            } else {
                dayRows
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var dayRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(dayNotes) { note in
                Button { navigation.openNoteFromCalendar(note.id) } label: {
                    MacNoteListRow(note: note, folderName: folderName(of: note))
                }
                .buttonStyle(MacRowPressStyle())
                .accessibilityIdentifier("mac-calendar-note-\(note.id.uuidString)")
            }
        }
        .padding(.horizontal, -DSSpacing.s3)
        .padding(.bottom, DSSpacing.s6)
    }

    private func folderName(of note: Note) -> String? {
        guard let id = note.projectID else { return nil }
        return projects.first { $0.id == id && $0.isUserVisible }?.displayName
    }

    private func step(_ delta: Int) {
        navigation.stepCalendar(delta, now: now, calendar: calendar)
    }

    private func goToToday() {
        navigation.showToday(now: now, calendar: calendar)
    }

}

// MARK: - Search

/// Search results in the workspace while the sidebar field has a query. Clearing the field returns to
/// what was showing before; choosing a result opens the note where it lives.
struct MacSearchPane: View {
    @Environment(AppLockModel.self) private var lock: AppLockModel?
    @Bindable var navigation: MacNavigation

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var allNotes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    @State private var selection: UUID?

    private var results: [Note] {
        searchNotes(userVisibleNotes(allNotes), query: navigation.searchQuery)
    }

    var body: some View {
        let results = results
        let query = navigation.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        // The same page column, margins and title as a folder, the calendar and Settings (B6), so
        // moving between them doesn't shift the left edge.
        VStack(alignment: .leading, spacing: 0) {
            MacPageHeader(title: "Search",
                          subtitle: results.isEmpty ? "No Results" : (results.count == 1 ? "1 Result" : "\(results.count) Results"),
                          subtitleIdentifier: "mac-search-count")
                .padding(.horizontal, MacPage.horizontalPadding)
                .padding(.top, MacPage.topPadding)
                .padding(.bottom, MacPage.headerSpacing - DSSpacing.s2)
                .frame(maxWidth: MacPage.maxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)

            if results.isEmpty {
                Text("No notes contain “\(query)”.")
                    .font(.body)
                    .foregroundStyle(Color.ds.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MacPage.horizontalPadding)
                    .frame(maxWidth: MacPage.maxWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            } else {
                // A real list: arrow keys move through results, Return opens one. The system
                // highlight is blue, so it is turned off and the selected row uses the accent plate.
                List(results, id: \.id, selection: $selection) { note in
                    MacNoteListRow(note: note, folderName: folderName(of: note),
                                   isHighlighted: false, isSelected: selection == note.id)
                        .padding(.horizontal, -DSSpacing.s1)
                        .tag(note.id)
                        .listRowSeparator(.hidden)
                        .listRowBackground(MacSelectionPlate(isSelected: selection == note.id))
                        .accessibilityIdentifier("mac-search-result-\(note.id.uuidString)")
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(MacSourceListChrome())
                .contextMenu(forSelectionType: UUID.self) { _ in } primaryAction: { ids in
                    if let id = ids.first { open(id) }
                }
                .onChange(of: selection) { _, id in
                    // A click opens the note at once, as in a folder.
                    if let id, NSApp.currentEvent?.type == .leftMouseUp || NSApp.currentEvent?.type == .leftMouseDown {
                        open(id)
                    }
                }
                .onKeyPress(.return) {
                    guard let selection else { return .ignored }
                    open(selection)
                    return .handled
                }
                // The list's own inset (~8 pt each side) is taken back from the page gutter, so a
                // result's title shares the header's left edge.
                .padding(.horizontal, MacPage.horizontalPadding - DSSpacing.s4)
                .frame(maxWidth: MacPage.maxWidth)
                .frame(maxWidth: .infinity)
                .absentBehindLock(lock?.contentIsProtected == true)
            }
        }
        .background(Color.ds.canvas)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-search")
    }

    private func folderName(of note: Note) -> String? {
        guard let id = note.projectID else { return nil }
        return projects.first { $0.id == id && $0.isUserVisible }?.displayName
    }

    private func open(_ id: UUID) {
        guard let note = allNotes.first(where: { $0.id == id }) else { return }
        let folder = note.projectID.flatMap { pid in projects.first { $0.id == pid && $0.isUserVisible }?.id }
        navigation.openNote(note.id, projectID: folder)
    }
}
