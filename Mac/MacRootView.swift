import SwiftUI
import SwiftData

/// Two-panel Mac shell: sidebar (Projects + Notes + Calendar/Settings) + workspace.
///
/// M1 ships standalone notes + basic editing. Projects, voice, calendar content, and sync land in
/// later milestones — the chrome reserves their places so navigation does not grow a third column.
struct MacRootView: View {
    @Environment(\.modelContext) private var context
    @State private var themeStore = ThemeStore()
    @State private var selection: MacWorkspaceSelection? = .notes
    @State private var selectedNoteID: UUID?
    @State private var expandedProjectIDs: Set<UUID> = []

    var body: some View {
        NavigationSplitView {
            MacSidebarView(
                selection: $selection,
                selectedNoteID: $selectedNoteID,
                expandedProjectIDs: $expandedProjectIDs,
                onNewNote: createNote
            )
            .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 360)
        } detail: {
            MacWorkspaceView(
                selection: selection,
                selectedNoteID: $selectedNoteID,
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
        .task {
            let store = SwiftDataNoteStore(context: context)
            try? store.purgeDeleted()
            try? store.purgeEmptyDrafts()
        }
    }

    private func createNote() {
        let store = SwiftDataNoteStore(context: context)
        do {
            let note = try store.createDraft()
            selectedNoteID = note.id
            selection = .notes
        } catch {
            // Persistence errors surface in later milestones with honest UI; M1 keeps the shell quiet.
        }
    }
}

enum MacWorkspaceSelection: Hashable {
    case notes
    case calendar
    case settings
}
