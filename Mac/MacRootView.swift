import SwiftUI
import SwiftData

/// Two-panel Mac shell: sidebar + workspace. No icon rail, no third notes column.
struct MacRootView: View {
    @Environment(\.modelContext) private var context
    @State private var themeStore = ThemeStore()
    @State private var selection: MacWorkspaceSelection = .notes
    @State private var selectedNoteID: UUID?
    @State private var activeProjectID: UUID?
    @State private var searchQuery = ""
    @State private var isSearchPresented = false

    var body: some View {
        NavigationSplitView {
            MacSidebarView(
                selection: $selection,
                selectedNoteID: $selectedNoteID,
                activeProjectID: $activeProjectID,
                searchQuery: $searchQuery,
                isSearchPresented: $isSearchPresented,
                onNewNote: createNote
            )
            .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 360)
        } detail: {
            MacWorkspaceView(
                selection: selection,
                selectedNoteID: $selectedNoteID,
                searchQuery: $searchQuery,
                isSearchPresented: $isSearchPresented,
                onNewNote: createNote
            )
        }
        .navigationSplitViewStyle(.balanced)
        .preferredColorScheme(themeStore.colorScheme)
        .environment(themeStore)
        .background(Color.ds.groupedCanvas)
        .onReceive(NotificationCenter.default.publisher(for: .asToldNewNote)) { _ in
            createNote()
        }
        .onReceive(NotificationCenter.default.publisher(for: .asToldFocusSearch)) { _ in
            selection = .search
            isSearchPresented = true
            selectedNoteID = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .asToldOpenCalendar)) { _ in
            selection = .calendar
            isSearchPresented = false
            selectedNoteID = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .asToldOpenSettings)) { _ in
            selection = .settings
            isSearchPresented = false
            selectedNoteID = nil
        }
        .task {
            #if DEBUG
            if let id = MacDebugSeed.applyIfNeeded(in: context) {
                selectedNoteID = id
                selection = .notes
            }
            #endif
            let store = SwiftDataNoteStore(context: context)
            try? store.purgeDeleted()
            try? store.purgeEmptyDrafts()
        }
    }

    private func createNote() {
        let store = SwiftDataNoteStore(context: context)
        do {
            let note = try store.createDraft(projectID: activeProjectID)
            selectedNoteID = note.id
            selection = .notes
            isSearchPresented = false
            searchQuery = ""
        } catch {}
    }
}

enum MacWorkspaceSelection: Hashable {
    case notes
    case calendar
    case settings
    case search
}
