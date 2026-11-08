import SwiftUI
import SwiftData

/// Unified library body: expandable Projects + standalone Notes.
struct LibraryNotesList: View {
    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    var onSelect: (Note) -> Void
    var onDelete: (Note) -> Void
    var onDeleteNotes: ([Note]) -> Void = { _ in }
    /// Opens the folder. The Bool asks the folder to start a new note once it is on screen.
    var onOpenFolder: (Project, Bool) -> Void = { _, _ in }
    @Binding var activeProjectID: UUID?

    @State private var collapsedProjectIDs: Set<UUID> = []
    @State private var renameTarget: Project?
    @State private var renameText = ""
    @State private var deleteTarget: Project?
    @State private var moveNote: Note?
    @State private var selectingNotes = false
    @State private var editingLibrary = false
    @State private var selectedNoteIDs: Set<UUID> = []
    @State private var selectedFolderIDs: Set<UUID> = []

    private var visibleProjects: [Project] { projects.filter(\.isUserVisible) }
    private var visibleNotes: [Note] { userVisibleNotes(notes) }
    private var standalone: [Note] { visibleNotes.filter(\.isStandalone) }
    private var allSelected: Bool {
        !visibleNotes.isEmpty && visibleNotes.allSatisfy { selectedNoteIDs.contains($0.id) }
    }

    var body: some View {
        List {
            // Labels are rows, not section headers. A header pins while the list scrolls and
            // draws over the row beneath it — "Folders" was sitting on "No folders yet".
            Section {
                sectionLabel("Folders", tint: Color.ds.iconCalendar, showsLibraryActions: true)
                if visibleProjects.isEmpty {
                    ProjectsEmptyState()
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(visibleProjects, id: \.id) { project in
                        projectSection(project)
                    }
                }
            }

            Section {
                sectionLabel("Notes", tint: Color.ds.iconCompose)
                if standalone.isEmpty {
                    Text("No standalone notes")
                        .font(.ds.noteBody)
                        .foregroundStyle(Color.ds.textPrimary)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .accessibilityIdentifier("library-empty-notes")
                } else {
                    ForEach(standalone) { note in
                        noteRow(note)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.ds.groupedCanvas)
        .accessibilityIdentifier("library-list")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selectingNotes || editingLibrary {
                selectionBar
            }
        }
        .alert("Rename Folder", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Rename") {
                if let project = renameTarget {
                    try? SwiftDataProjectStore(context: context).rename(project, to: renameText)
                }
                renameTarget = nil
            }
        }
        .confirmationDialog(
            "Delete Folder?",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Folder", role: .destructive) {
                if let project = deleteTarget {
                    try? SwiftDataProjectStore(context: context).deleteProjectRetainingNotes(project)
                    collapsedProjectIDs.insert(project.id)
                    if activeProjectID == project.id { activeProjectID = nil }
                }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Notes inside stay in your library as standalone notes.")
        }
        .fullScreenCover(item: $moveNote) { note in
            MoveToProjectSheet(note: note)
        }
    }

    private func sectionLabel(_ title: String, tint: Color, showsLibraryActions: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            LibrarySectionHeader(title: title, tint: tint)
            Spacer(minLength: DSSpacing.s2)
            if showsLibraryActions, !visibleNotes.isEmpty || !visibleProjects.isEmpty {
                libraryActions
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: DSSpacing.s5, bottom: 0, trailing: DSSpacing.s5))
    }

    /// Library actions belong beside the content heading, below the persistent capture header.
    @ViewBuilder
    private var libraryActions: some View {
        if selectingNotes || editingLibrary {
            Button("Done") { endSelection() }
                .font(.ds.preview.weight(.medium))
                .foregroundStyle(Color.ds.textPrimary)
                .frame(minWidth: 44, minHeight: 44)
                .buttonStyle(.plain)
                .accessibilityIdentifier("library-select-done")
        } else {
            Menu {
                Button("Select", systemImage: "checkmark.circle") {
                    selectingNotes = false
                    selectedNoteIDs = []
                    selectedFolderIDs = []
                    editingLibrary = true
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.ds.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More")
            .accessibilityIdentifier("library-more")
        }
    }

    @ViewBuilder
    private func projectSection(_ project: Project) -> some View {
        Button {
            if editingLibrary {
                if selectedFolderIDs.contains(project.id) {
                    selectedFolderIDs.remove(project.id)
                } else {
                    selectedFolderIDs.insert(project.id)
                }
            } else {
                activeProjectID = project.id
                onOpenFolder(project, false)
            }
        } label: {
            HStack {
                if editingLibrary {
                    Image(systemName: selectedFolderIDs.contains(project.id) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(Color.ds.textPrimary)
                }
                Image(systemName: "folder")
                    .foregroundStyle(Color.ds.textSecondary)
                Text(project.displayName)
                    .font(.ds.noteTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ds.textTertiary)
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .contextMenu {
            Button("New Note") {
                activeProjectID = project.id
                onOpenFolder(project, true)
            }
            Button("Rename…") {
                renameTarget = project
                renameText = project.displayName
            }
            Button("Delete Folder…", role: .destructive) { deleteTarget = project }
        }
        .accessibilityIdentifier("library-project-\(project.id.uuidString)")
    }

    private var editSelectionComplete: Bool {
        if editingLibrary {
            let foldersDone = visibleProjects.isEmpty || allFoldersSelected
            let notesDone = visibleNotes.isEmpty || allSelected
            return foldersDone && notesDone && (!visibleProjects.isEmpty || !visibleNotes.isEmpty)
        }
        return allSelected
    }

    private var allFoldersSelected: Bool {
        !visibleProjects.isEmpty && visibleProjects.allSatisfy { selectedFolderIDs.contains($0.id) }
    }

    private var selectionBar: some View {
        let nothingChosen = editingLibrary
            ? selectedFolderIDs.isEmpty && selectedNoteIDs.isEmpty
            : selectedNoteIDs.isEmpty
        return HStack(spacing: DSSpacing.s4) {
            Button(editSelectionComplete ? "Deselect All" : "Select All") {
                if editingLibrary {
                    if allFoldersSelected && allSelected {
                        selectedFolderIDs = []
                        selectedNoteIDs = []
                    } else {
                        selectedFolderIDs = Set(visibleProjects.map(\.id))
                        selectedNoteIDs = Set(visibleNotes.map(\.id))
                    }
                } else {
                    selectedNoteIDs = allSelected ? [] : Set(visibleNotes.map(\.id))
                }
            }
            .font(.ds.preview.weight(.medium))
            .foregroundStyle(Color.ds.textPrimary)
            Spacer()
            Button("Delete", role: .destructive) {
                deleteSelection()
            }
            .font(.ds.preview.weight(.medium))
            .disabled(nothingChosen)
        }
        .padding(.horizontal, DSSpacing.s5)
        .padding(.vertical, DSSpacing.s3)
        .background(Color.ds.surface)
        .accessibilityIdentifier("library-selection-bar")
    }

    private func noteRow(_ note: Note) -> some View {
        Button {
            if selectingNotes || editingLibrary {
                if selectedNoteIDs.contains(note.id) {
                    selectedNoteIDs.remove(note.id)
                } else {
                    selectedNoteIDs.insert(note.id)
                }
            } else {
                activeProjectID = note.projectID
                onSelect(note)
            }
        } label: {
            HStack(spacing: DSSpacing.s3) {
                if selectingNotes || editingLibrary {
                    Image(systemName: selectedNoteIDs.contains(note.id) ? "checkmark.circle.fill" : "circle")
                        .font(.body)
                        .foregroundStyle(Color.ds.textPrimary)
                        .accessibilityHidden(true)
                }
                NoteRow(note: note)
            }
        }
        .accessibilityAddTraits((selectingNotes || editingLibrary) && selectedNoteIDs.contains(note.id) ? .isSelected : [])
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(
            top: DSSpacing.s1,
            leading: DSSpacing.s4,
            bottom: DSSpacing.s1,
            trailing: DSSpacing.s4
        ))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { onDelete(note) } label: {
                Label("Delete", systemImage: "trash")
            }
            Button { moveNote = note } label: {
                Label("Move", systemImage: "folder")
            }
            .tint(Color.ds.textSecondary)
        }
        .contextMenu {
            Button("Move to Folder…") { moveNote = note }
            if note.projectID != nil {
                Button("Move to Standalone Notes") {
                    try? SwiftDataProjectStore(context: context).move(note, to: nil)
                }
            }
            Button("Delete", role: .destructive) { onDelete(note) }
        }
        .accessibilityIdentifier("library-note-\(note.id.uuidString)")
    }

    private func endSelection() {
        selectingNotes = false
        editingLibrary = false
        selectedNoteIDs = []
        selectedFolderIDs = []
    }

    private func deleteSelection() {
        if editingLibrary {
            let store = SwiftDataProjectStore(context: context)
            for project in visibleProjects where selectedFolderIDs.contains(project.id) {
                try? store.deleteProjectRetainingNotes(project)
                if activeProjectID == project.id { activeProjectID = nil }
            }
        }
        let chosen = visibleNotes.filter { selectedNoteIDs.contains($0.id) }
        if !chosen.isEmpty { onDeleteNotes(chosen) }
        endSelection()
    }
}
