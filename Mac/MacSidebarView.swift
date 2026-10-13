import SwiftUI
import SwiftData

/// Left sidebar only — Projects + Notes + Calendar/Settings. No icon rail.
struct MacSidebarView: View {
    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    @Binding var selection: MacWorkspaceSelection
    @Binding var selectedNoteID: UUID?
    /// When set, New Note / context create lands inside this project.
    @Binding var activeProjectID: UUID?
    @Binding var searchQuery: String
    @Binding var isSearchPresented: Bool
    var onNewNote: () -> Void
    var onQuickVoice: () -> Void = {}
    /// Soft-deletes with Undo, from the list — never from inside the editor (`RULES.md` §4).
    var onDeleteNote: (Note) -> Void = { _ in }

    @State private var collapsedProjectIDs: Set<UUID> = []
    @State private var renameTarget: Project?
    @State private var renameText = ""
    @State private var showCreateProject = false
    @State private var createProjectName = ""
    @State private var deleteTarget: Project?
    @State private var moveNote: Note?

    private var visibleProjects: [Project] { projects.filter(\.isUserVisible) }
    private var standalone: [Note] {
        userVisibleNotes(notes).filter(\.isStandalone)
    }

    var body: some View {
        VStack(spacing: 0) {
            MacSidebarHeader(
                onSearch: {
                    selection = .search
                    isSearchPresented = true
                    selectedNoteID = nil
                    activeProjectID = nil
                },
                onNewNote: onNewNote,
                onQuickVoice: onQuickVoice
            )

            List {
                Section {
                    if visibleProjects.isEmpty {
                        ProjectsEmptyState()
                            .listRowInsets(sidebarInsets)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    } else {
                        ForEach(visibleProjects, id: \.id) { project in
                            projectRows(project)
                        }
                    }
                    Button {
                        createProjectName = ""
                        showCreateProject = true
                    } label: {
                        Label("New Project", systemImage: "folder.badge.plus")
                            .font(.ds.caption)
                            .foregroundStyle(Color.ds.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(sidebarInsets)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .accessibilityIdentifier("mac-new-project")
                } header: {
                    LibrarySectionHeader(title: "Projects")
                }

                Section {
                    if standalone.isEmpty {
                        Text("No standalone notes")
                            .font(.ds.caption)
                            .foregroundStyle(Color.ds.textTertiary)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    } else {
                        ForEach(standalone, id: \.id) { note in
                            noteButton(note, indented: false)
                                .contextMenu { noteMenu(note) }
                        }
                    }
                } header: {
                    LibrarySectionHeader(title: "Notes")
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            // Delete with the list focused (never while typing in a note) removes the selected note.
            .onDeleteCommand {
                if let id = selectedNoteID, let note = notes.first(where: { $0.id == id }) { onDeleteNote(note) }
            }

            Divider().overlay(Color.ds.border.opacity(0.7))

            MacSidebarFooter(
                selection: selection,
                onCalendar: {
                    selection = .calendar
                    selectedNoteID = nil
                    isSearchPresented = false
                    activeProjectID = nil
                },
                onSettings: {
                    selection = .settings
                    selectedNoteID = nil
                    isSearchPresented = false
                    activeProjectID = nil
                }
            )
        }
        .background(Color.ds.sidebar)
        .accessibilityIdentifier("mac-sidebar")
        .alert("New Project", isPresented: $showCreateProject) {
            TextField("Name", text: $createProjectName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { createProject() }
        } message: {
            Text("Projects are flat folders for related notes.")
        }
        .alert("Rename Project", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Save") { commitRename() }
        }
        .alert("Delete Project?", isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("Cancel", role: .cancel) { deleteTarget = nil }
            Button("Delete Project", role: .destructive) { commitDelete() }
        } message: {
            Text("Notes inside stay in your library as standalone notes. The notes themselves are not deleted.")
        }
        .sheet(item: $moveNote) { note in
            MacMoveToProjectSheet(note: note) {
                moveNote = nil
            }
        }
    }

    @ViewBuilder
    private func projectRows(_ project: Project) -> some View {
        let expanded = !collapsedProjectIDs.contains(project.id)
        Button {
            toggleExpanded(project.id)
            activeProjectID = project.id
        } label: {
            HStack(spacing: DSSpacing.s2) {
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ds.textTertiary)
                    .frame(width: 12)
                Image(systemName: "folder")
                    .foregroundStyle(Color.ds.textSecondary)
                Text(project.displayName)
                    .font(.ds.noteTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DSSpacing.s3)
            .padding(.vertical, DSSpacing.s2 + 2)
            .background(
                activeProjectID == project.id && selectedNoteID == nil
                    ? Color.ds.selection : Color.clear,
                in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(sidebarInsets)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .contextMenu { projectMenu(project) }
        .accessibilityLabel("Project \(project.displayName)")
        .accessibilityHint(expanded ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("mac-project-\(project.id.uuidString)")

        if expanded {
            let members = userVisibleNotes(notes).filter { $0.projectID == project.id }
            if members.isEmpty {
                Text("No notes in this project")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textTertiary)
                    .padding(.leading, DSSpacing.s6)
                    .listRowInsets(sidebarInsets)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(members, id: \.id) { note in
                    noteButton(note, indented: true)
                        .contextMenu { noteMenu(note) }
                }
            }
        }
    }

    private func noteButton(_ note: Note, indented: Bool) -> some View {
        Button {
            selectedNoteID = note.id
            selection = .notes
            isSearchPresented = false
            activeProjectID = note.projectID
        } label: {
            MacSidebarNoteRow(
                note: note,
                isSelected: selectedNoteID == note.id
            )
            .padding(.leading, indented ? DSSpacing.s5 : 0)
        }
        .buttonStyle(.plain)
        .listRowInsets(sidebarInsets)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityIdentifier("mac-note-\(note.id.uuidString)")
    }

    @ViewBuilder
    private func projectMenu(_ project: Project) -> some View {
        Button("New Note in Project") {
            activeProjectID = project.id
            collapsedProjectIDs.remove(project.id)
            onNewNote()
        }
        Button("Rename…") {
            renameTarget = project
            renameText = project.displayName
        }
        Divider()
        Button("Delete Project…", role: .destructive) {
            deleteTarget = project
        }
    }

    @ViewBuilder
    private func noteMenu(_ note: Note) -> some View {
        Button("Move to Project…") { moveNote = note }
        if note.projectID != nil {
            Button("Move to Standalone Notes") {
                try? SwiftDataProjectStore(context: context).move(note, to: nil)
            }
        }
        ForEach(visibleProjects.filter { $0.id != note.projectID }, id: \.id) { project in
            Button("Move to \(project.displayName)") {
                try? SwiftDataProjectStore(context: context).move(note, to: project)
                collapsedProjectIDs.remove(project.id)
            }
        }
        Divider()
        Button("Delete Note", role: .destructive) { onDeleteNote(note) }
    }

    private var sidebarInsets: EdgeInsets {
        EdgeInsets(top: DSSpacing.s1, leading: DSSpacing.s2,
                   bottom: DSSpacing.s1, trailing: DSSpacing.s2)
    }

    private func toggleExpanded(_ id: UUID) {
        if collapsedProjectIDs.contains(id) {
            collapsedProjectIDs.remove(id)
        } else {
            collapsedProjectIDs.insert(id)
        }
    }

    private func createProject() {
        let store = SwiftDataProjectStore(context: context)
        guard let project = try? store.createProject(name: createProjectName) else { return }
        collapsedProjectIDs.remove(project.id)
        activeProjectID = project.id
    }

    private func commitRename() {
        guard let project = renameTarget else { return }
        try? SwiftDataProjectStore(context: context).rename(project, to: renameText)
        renameTarget = nil
    }

    private func commitDelete() {
        guard let project = deleteTarget else { return }
        try? SwiftDataProjectStore(context: context).deleteProjectRetainingNotes(project)
        collapsedProjectIDs.insert(project.id)
        if activeProjectID == project.id { activeProjectID = nil }
        deleteTarget = nil
    }
}

// MARK: - Move sheet

private struct MacMoveToProjectSheet: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    let note: Note
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s4) {
            Text("Move to Project")
                .font(.ds.groupTitle)
            Text(normalizedTitle(note.title) ?? "Untitled")
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
            List {
                Button("Standalone Notes") {
                    try? SwiftDataProjectStore(context: context).move(note, to: nil)
                    onDismiss()
                }
                ForEach(projects.filter(\.isUserVisible), id: \.id) { project in
                    Button(project.displayName) {
                        try? SwiftDataProjectStore(context: context).move(note, to: project)
                        onDismiss()
                    }
                }
            }
            .frame(minHeight: 220)
            HStack {
                Spacer()
                Button("Cancel", action: onDismiss)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(DSSpacing.s6)
        .frame(width: 360, height: 360)
    }
}

// MARK: - Chrome

private struct MacSidebarHeader: View {
    var onSearch: () -> Void
    var onNewNote: () -> Void
    var onQuickVoice: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s4) {
            HStack(spacing: DSSpacing.s2) {
                FeatherMark(size: 18)
                Text("As Told")
                    .font(.ds.groupTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                Spacer(minLength: 0)
            }

            HStack(spacing: DSSpacing.s2) {
                MacChromeButton(systemImage: "magnifyingglass", label: "Search",
                                help: "Search notes", enabled: true, action: onSearch)
                // One control, two ways to start (owner decision 2026-10-12): a click is always a typed
                // note, straight away; the arrow offers New Voice Note, so voice is findable without
                // knowing ⇧⌘R. The editor's toolbar mic is the only other mic: it speaks into the open note.
                Menu {
                    Button("New Note", systemImage: "square.and.pencil", action: onNewNote)
                    Button("New Voice Note", systemImage: "mic", action: onQuickVoice)
                        .disabled(!MacTranscriptionConfig.isVoiceAvailable)
                        .help(MacTranscriptionConfig.isVoiceAvailable ? "New Voice Note (⇧⌘R)"
                                                                       : MacTranscriptionConfig.unavailableHelp)
                } label: {
                    Image(systemName: "square.and.pencil")
                } primaryAction: {
                    onNewNote()
                }
                .menuStyle(.button)
                .menuIndicator(.visible)
                .fixedSize()
                .help("New Note — click the arrow for New Voice Note")
                .accessibilityLabel("New Note")
                .accessibilityHint("Creates a note. More options include New Voice Note.")
                .accessibilityIdentifier("mac-new-note-button")
            }
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.top, DSSpacing.s5)
        .padding(.bottom, DSSpacing.s4)
    }
}

private struct MacChromeButton: View {
    let systemImage: String
    let label: String
    let help: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(enabled ? Color.ds.textPrimary : Color.ds.textTertiary)
                .frame(width: 34, height: 30)
                .background(
                    Color.ds.surface.opacity(enabled ? 1 : 0.6),
                    in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
                        .strokeBorder(Color.ds.border.opacity(0.85), lineWidth: DSInteraction.borderWidth)
                )
                .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityHint(enabled ? "" : "Unavailable until Mac voice security ships")
    }
}

private struct MacSidebarFooter: View {
    let selection: MacWorkspaceSelection
    var onCalendar: () -> Void
    var onSettings: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.s1) {
            row(title: "Calendar", systemImage: "calendar",
                selected: selection == .calendar, action: onCalendar)
            row(title: "Settings", systemImage: "gearshape",
                selected: selection == .settings, action: onSettings)
        }
        .padding(.horizontal, DSSpacing.s2)
        .padding(.vertical, DSSpacing.s3)
    }

    private func row(title: String, systemImage: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.ds.preview)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DSSpacing.s3)
                .padding(.vertical, DSSpacing.s2 + 2)
                .background(
                    selected ? Color.ds.selection : Color.clear,
                    in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected ? Color.ds.textPrimary : Color.ds.textSecondary)
        .accessibilityLabel(title)
        .accessibilityIdentifier("mac-footer-\(title.lowercased())")
    }
}

private struct MacSidebarNoteRow: View {
    let note: Note
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Text(normalizedTitle(note.title) ?? "Untitled")
                .font(.ds.noteTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .lineLimit(1)
            if let excerpt {
                Text(excerpt)
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, DSSpacing.s3)
        .padding(.vertical, DSSpacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSelected ? Color.ds.selection : Color.clear,
            in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
        )
        .contentShape(Rectangle())
    }

    private var excerpt: String? {
        let visible = MarkupDocument(note.body).visibleText()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !visible.isEmpty else { return nil }
        return visible.replacingOccurrences(of: "\n", with: " ")
    }
}
