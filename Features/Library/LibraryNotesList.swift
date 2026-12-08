import SwiftUI
import SwiftData

/// Unified library body: expandable Projects + standalone Notes.
struct LibraryNotesList: View {
    @Environment(\.modelContext) private var context
    @Environment(FolderMutations.self) private var folderMutations

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    /// Only counted: the row at the foot of the library shows while something is in Recently Deleted.
    @Query(filter: #Predicate<Note> { $0.deletedAt != nil })
    private var deletedNotes: [Note]

    var onSelect: (Note) -> Void
    var onDelete: (Note) -> Void
    var onDeleteNotes: ([Note]) -> Void = { _ in }
    /// Opens the folder. The Bool asks the folder to start a new note once it is on screen.
    var onOpenFolder: (Project, Bool) -> Void = { _, _ in }
    var onOpenRecentlyDeleted: () -> Void = {}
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
                sectionLabel("Folders", showsLibraryActions: true)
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
                sectionLabel("Notes")
                if standalone.isEmpty {
                    Text("No standalone notes")
                        .font(.ds.noteBody)
                        .foregroundStyle(Color.ds.textSecondary)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .accessibilityIdentifier("library-empty-notes")
                } else {
                    ForEach(standalone) { note in
                        noteRow(note)
                    }
                }
            }

            // Last, and only while it holds something (moved out of Settings 2026-12-08). Hidden while
            // selecting, so Select All never reaches past the library into the bin.
            let deletedCount = RecentlyDeleted.notes(deletedNotes).count
            if deletedCount > 0, !(selectingNotes || editingLibrary) {
                Section {
                    recentlyDeletedRow(count: deletedCount)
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
                    folderMutations.rename(project, to: renameText, in: context)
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
                    folderMutations.delete(project, in: context) {
                        collapsedProjectIDs.insert(project.id)
                        if activeProjectID == project.id { activeProjectID = nil }
                    }
                }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Notes inside stay in your library as standalone notes.")
        }
        .sheet(item: $moveNote) { note in
            MoveToProjectSheet(note: note)
        }
        #if DEBUG
        .task {
            guard DebugLaunch.openLibrarySelection else { return }
            editingLibrary = true
            if let first = standalone.first { selectedNoteIDs = [first.id] }
        }
        #endif
    }

    private func sectionLabel(_ title: String, showsLibraryActions: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            DSSectionHeader(title)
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
                .buttonStyle(DSTextButtonStyle())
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
                    .foregroundStyle(Color.ds.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(DSRowPressStyle())
        .accessibilityAddTraits(editingLibrary && selectedFolderIDs.contains(project.id) ? .isSelected : [])
        .listRowBackground(rowBackground(selected: editingLibrary && selectedFolderIDs.contains(project.id)))
        .listRowInsets(Self.rowInsets)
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

    private func recentlyDeletedRow(count: Int) -> some View {
        Button(action: onOpenRecentlyDeleted) {
            HStack {
                Image(systemName: "trash")
                    .foregroundStyle(Color.ds.textSecondary)
                    .accessibilityHidden(true)
                Text("Recently Deleted")
                    .font(.ds.noteTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text("\(count)")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ds.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(DSRowPressStyle())
        .listRowBackground(Color.clear)
        .listRowInsets(Self.rowInsets)
        .padding(.top, DSSpacing.s4)
        .accessibilityLabel("Recently Deleted, \(count == 1 ? "1 note" : "\(count) notes")")
        .accessibilityIdentifier("library-recently-deleted")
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
            .buttonStyle(DSTextButtonStyle())
            Spacer()
            Button("Delete", role: .destructive) {
                deleteSelection()
            }
            .buttonStyle(DSTextButtonStyle())
            .disabled(nothingChosen)
        }
        // The text buttons carry their own 44-pt height, which the old 12-pt padding approximated.
        .padding(.horizontal, DSSpacing.s5)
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
        .buttonStyle(DSRowPressStyle())
        .listRowBackground(rowBackground(
            selected: (selectingNotes || editingLibrary) && selectedNoteIDs.contains(note.id)))
        .listRowInsets(Self.rowInsets)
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
                    folderMutations.move(note, to: nil, in: context)
                }
            }
            Button("Delete", role: .destructive) { onDelete(note) }
        }
        .accessibilityIdentifier("library-note-\(note.id.uuidString)")
    }

    /// One leading edge for the whole library (B3): section labels, folder rows, and note rows all
    /// start at the page margin, so their text — and the hairlines under them — line up. Note rows
    /// used to sit 4 pt left of everything else.
    static let rowInsets = EdgeInsets(top: DSSpacing.s1, leading: DSSpacing.screenH,
                                      bottom: DSSpacing.s1, trailing: DSSpacing.screenH)

    /// Selected rows carry the neutral `selection` fill as well as the filled circle, so the state
    /// reads at a glance and never by the glyph alone. Unselected rows stay flat.
    private func rowBackground(selected: Bool) -> Color {
        selected ? Color.ds.selection : Color.clear
    }

    private func endSelection() {
        selectingNotes = false
        editingLibrary = false
        selectedNoteIDs = []
        selectedFolderIDs = []
    }

    private func deleteSelection() {
        if editingLibrary {
            for project in visibleProjects where selectedFolderIDs.contains(project.id) {
                folderMutations.delete(project, in: context) {
                    if activeProjectID == project.id { activeProjectID = nil }
                }
            }
        }
        let chosen = visibleNotes.filter { selectedNoteIDs.contains($0.id) }
        if !chosen.isEmpty { onDeleteNotes(chosen) }
        endSelection()
    }
}
