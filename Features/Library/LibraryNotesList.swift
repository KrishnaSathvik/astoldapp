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
    var onNewNoteInProject: (Project) -> Void
    @Binding var activeProjectID: UUID?

    @State private var collapsedProjectIDs: Set<UUID> = []
    @State private var showCreateProject = false
    @State private var createName = ""
    @State private var renameTarget: Project?
    @State private var renameText = ""
    @State private var deleteTarget: Project?
    @State private var moveNote: Note?

    private var visibleProjects: [Project] { projects.filter(\.isUserVisible) }
    private var standalone: [Note] { userVisibleNotes(notes).filter(\.isStandalone) }

    var body: some View {
        List {
            Section {
                if visibleProjects.isEmpty {
                    ProjectsEmptyState()
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(visibleProjects, id: \.id) { project in
                        projectSection(project)
                    }
                }
                Button {
                    createName = ""
                    showCreateProject = true
                } label: {
                    Label("New Project", systemImage: "folder.badge.plus")
                        .font(.ds.preview)
                }
                .accessibilityIdentifier("library-new-project")
            } header: {
                LibrarySectionHeader(title: "Projects")
            }

            Section {
                if standalone.isEmpty {
                    Text("No standalone notes")
                        .font(.ds.preview)
                        .foregroundStyle(Color.ds.textSecondary)
                        .listRowBackground(Color.ds.surface)
                        .accessibilityIdentifier("library-empty-notes")
                } else {
                    ForEach(standalone) { note in
                        noteRow(note)
                    }
                }
            } header: {
                LibrarySectionHeader(title: "Notes")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ds.groupedCanvas)
        .accessibilityIdentifier("library-list")
        .alert("New Project", isPresented: $showCreateProject) {
            TextField("Name", text: $createName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { createProject() }
        }
        .alert("Rename Project", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Save") {
                if let project = renameTarget {
                    try? SwiftDataProjectStore(context: context).rename(project, to: renameText)
                }
                renameTarget = nil
            }
        }
        .confirmationDialog(
            "Delete Project?",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Project", role: .destructive) {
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
        .sheet(item: $moveNote) { note in
            MoveToProjectSheet(note: note)
        }
    }

    @ViewBuilder
    private func projectSection(_ project: Project) -> some View {
        let expanded = !collapsedProjectIDs.contains(project.id)
        Button {
            toggle(project.id)
            activeProjectID = project.id
        } label: {
            HStack {
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ds.textTertiary)
                Image(systemName: "folder")
                    .foregroundStyle(Color.ds.textSecondary)
                Text(project.displayName)
                    .font(.ds.noteTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.ds.surface)
        .contextMenu {
            Button("New Note") { onNewNoteInProject(project) }
            Button("Rename…") {
                renameTarget = project
                renameText = project.displayName
            }
            Button("Delete Project…", role: .destructive) { deleteTarget = project }
        }
        .accessibilityIdentifier("library-project-\(project.id.uuidString)")

        if expanded {
            let members = userVisibleNotes(notes).filter { $0.projectID == project.id }
            if members.isEmpty {
                Text("No notes in this project")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textTertiary)
                    .listRowBackground(Color.ds.surface)
            } else {
                ForEach(members) { note in
                    noteRow(note)
                }
            }
        }
    }

    private func noteRow(_ note: Note) -> some View {
        Button {
            activeProjectID = note.projectID
            onSelect(note)
        } label: {
            NoteRow(note: note)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.ds.surface)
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
            Button("Move to Project…") { moveNote = note }
            if note.projectID != nil {
                Button("Move to Standalone Notes") {
                    try? SwiftDataProjectStore(context: context).move(note, to: nil)
                }
            }
            Button("Delete", role: .destructive) { onDelete(note) }
        }
        .accessibilityIdentifier("library-note-\(note.id.uuidString)")
    }

    private func toggle(_ id: UUID) {
        if collapsedProjectIDs.contains(id) {
            collapsedProjectIDs.remove(id)
        } else {
            collapsedProjectIDs.insert(id)
        }
    }

    private func createProject() {
        guard let project = try? SwiftDataProjectStore(context: context).createProject(name: createName)
        else { return }
        collapsedProjectIDs.remove(project.id)
        activeProjectID = project.id
    }
}
