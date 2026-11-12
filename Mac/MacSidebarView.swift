import SwiftUI
import SwiftData

/// The Mac sidebar: Folders, standalone Notes, and Calendar / Settings pinned underneath.
///
/// Folders are destinations. Selecting one opens its notes in the workspace; they are never nested
/// under it here, so a note has exactly one place in the sidebar — its folder, or the Notes list.
/// New Note and New Voice Note live on the Notes header. Search sits at the foot, above Calendar.
struct MacSidebarView: View {
    @Environment(\.modelContext) private var context
    @Environment(FolderMutations.self) private var folderMutations
    @Environment(\.openWindow) private var openWindow
    @Environment(AppLockModel.self) private var lock: AppLockModel?

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    @Bindable var navigation: MacNavigation
    var onNewFolder: () -> Void
    var onNewNote: (UUID?) -> Void
    var onNewVoiceNote: () -> Void = {}
    /// Soft-deletes with Undo — from the list, never from inside the editor (`RULES.md` §4).
    var onDeleteNotes: ([Note]) -> Void

    @State private var renameTarget: Project?
    @State private var renameText = ""
    @State private var deleteTargets: [Project] = []
    @State private var dropTarget: UUID?
    @FocusState private var searchFocused: Bool

    private var visibleProjects: [Project] { projects.filter(\.isUserVisible) }
    private var visibleNotes: [Note] { userVisibleNotes(notes) }
    private var standalone: [Note] { visibleNotes.filter(\.isStandalone) }

    private func count(in project: Project) -> Int {
        visibleNotes.reduce(0) { $0 + ($1.projectID == project.id ? 1 : 0) }
    }

    private var listSelection: Binding<Set<MacSidebarItem>> {
        Binding(
            get: {
                navigation.sidebarSelection.filter {
                    switch $0 {
                    case .folder, .note: return true
                    case .calendar, .settings: return false
                    }
                }
            },
            set: { navigation.select($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            List(selection: listSelection) {
                // Interactive headings are rows: native section headers flatten their buttons
                // into static text in the accessibility tree.
                Section {
                    MacSidebarSectionHeader(title: "Folders", tint: MacTint.folder) {
                        MacAddButton(symbol: "folder.badge.plus", tint: MacTint.folder,
                                     help: "New Folder (⇧⌘N)", identifier: "mac-new-folder",
                                     action: onNewFolder)
                    }
                    .selectionDisabled()

                    if visibleProjects.isEmpty {
                        MacSidebarStartRow(symbol: "folder.badge.plus", tint: MacTint.folder,
                                           title: "New Folder", identifier: "mac-no-folders") {
                            onNewFolder()
                        }
                        .selectionDisabled()
                    }
                    ForEach(visibleProjects, id: \.id) { project in
                        folderRow(project)
                    }
                }

                Section {
                    MacSidebarSectionHeader(title: "Notes", tint: MacTint.note) {
                        // These notes live outside folders. A voice note started here does too.
                        HStack(spacing: 4) {
                            MacAddButton(symbol: "mic", tint: MacTint.voice,
                                         help: MacTranscriptionConfig.isVoiceAvailable
                                             ? "New Voice Note"
                                             : MacTranscriptionConfig.unavailableHelp,
                                         identifier: "mac-new-voice-note",
                                         action: onNewVoiceNote)
                                .disabled(!MacTranscriptionConfig.isVoiceAvailable)
                            MacAddButton(symbol: "square.and.pencil", tint: MacTint.note,
                                         help: "New Note, not in a folder", identifier: "mac-new-standalone-note") {
                                onNewNote(nil)
                            }
                        }
                    }
                    .dropDestination(for: MacNoteReference.self) { items, _ in
                        move(items, to: nil)
                    }
                    .selectionDisabled()

                    if standalone.isEmpty {
                        MacSidebarStartRow(symbol: "square.and.pencil", tint: MacTint.note,
                                           title: "New Note", identifier: "mac-no-notes") {
                            onNewNote(nil)
                        }
                        .selectionDisabled()
                    }
                    ForEach(standalone, id: \.id) { note in
                        MacSidebarNoteRow(note: note)
                            .tag(MacSidebarItem.note(note.id))
                            .draggable(MacNoteReference(id: note.id))
                            .accessibilityIdentifier("mac-note-\(note.id.uuidString)")
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Color.ds.canvas)
            .contextMenu(forSelectionType: MacSidebarItem.self) { items in
                menu(for: items)
            } primaryAction: { items in
                // Double-click opens the folder or note in its own window, as in Notes and Finder.
                if items.count == 1, let item = items.first { openInNewWindow(item) }
            }
            .onDeleteCommand(perform: deleteSelection)
            .clipped()
            .absentBehindLock(lock?.contentIsProtected == true)

            VStack(spacing: 2) {
                sidebarSearch
                    .padding(.bottom, DSSpacing.s2)
                MacSidebarPinnedRow(title: "Calendar", symbol: "calendar", tint: MacTint.calendar,
                                    isSelected: navigation.primarySelection == .calendar,
                                    identifier: "mac-open-calendar") {
                    navigation.showCalendar()
                }
                MacSidebarPinnedRow(title: "Settings", symbol: "person.fill", tint: MacTint.settings,
                                    isSelected: navigation.primarySelection == .settings,
                                    identifier: "mac-open-settings") {
                    navigation.showSettings()
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, DSSpacing.s2)
            .padding(.bottom, DSSpacing.s3)
            .background(Color.ds.canvas)
            .overlay(alignment: .top) {
                Rectangle().fill(Color.ds.separator.opacity(0.6)).frame(height: 1)
            }
        }
        .onChange(of: navigation.isSearchPresented, initial: true) { _, presented in
            if presented { searchFocused = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-sidebar")
        .alert("Rename Folder", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Rename") { commitRename() }
                .keyboardShortcut(.defaultAction)
        }
        .alert(deleteTitle, isPresented: Binding(
            get: { !deleteTargets.isEmpty },
            set: { if !$0 { deleteTargets = [] } }
        )) {
            Button("Cancel", role: .cancel) { deleteTargets = [] }
            Button(deleteTargets.count == 1 ? "Delete Folder" : "Delete Folders", role: .destructive) {
                commitDelete()
            }
        } message: {
            Text("Notes inside move to Notes. The notes themselves are not deleted.")
        }
    }

    // MARK: - Search

    /// At the foot of the sidebar, so the window toolbar stays clear of it.
    private var sidebarSearch: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.ds.textTertiary)
            TextField("Search", text: $navigation.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchFocused)
                .accessibilityIdentifier("mac-sidebar-search")
                .onKeyPress(.escape) {
                    navigation.endSearch()
                    searchFocused = false
                    return .handled
                }
            if !navigation.searchQuery.isEmpty {
                Button {
                    navigation.endSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ds.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(Color.ds.selection.opacity(0.55), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search")
    }

    // MARK: - Rows

    private func folderRow(_ project: Project) -> some View {
        Label {
            Text(project.displayName)
                .lineLimit(1)
                .truncationMode(.tail)
        } icon: {
            Image(systemName: "folder.fill")
                .foregroundStyle(MacTint.folder)
        }
        .badge(count(in: project))
        .tag(MacSidebarItem.folder(project.id))
        .dropDestination(for: MacNoteReference.self) { items, _ in
            move(items, to: project)
        } isTargeted: { targeted in
            dropTarget = targeted ? project.id : (dropTarget == project.id ? nil : dropTarget)
        }
        .listRowBackground(
            dropTarget == project.id
                ? RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.ds.selection)
                    .padding(.horizontal, 10)
                : nil
        )
        .accessibilityIdentifier("mac-folder-\(project.id.uuidString)")
    }

    // MARK: - Context menu

    @ViewBuilder
    private func menu(for items: Set<MacSidebarItem>) -> some View {
        let folders = visibleProjects.filter { items.contains(.folder($0.id)) }
        let chosenNotes = standalone.filter { items.contains(.note($0.id)) }

        if folders.count == 1, chosenNotes.isEmpty, let project = folders.first {
            Button("Open") { navigation.showFolder(project.id) }
            Button("Open in New Window") { openWindow(value: MacWindowTarget.folder(project.id)) }
            Divider()
            Button("New Note in \(project.displayName)") { onNewNote(project.id) }
            Button("Rename…") {
                renameText = project.displayName
                renameTarget = project
            }
            Divider()
            Button("Delete Folder…", role: .destructive) { deleteTargets = [project] }
        } else if chosenNotes.count == 1, folders.isEmpty, let note = chosenNotes.first {
            Button("Open") { navigation.openNote(note.id, projectID: nil) }
            Button("Open in New Window") { openWindow(value: MacWindowTarget.note(note.id)) }
            Divider()
            moveMenu(for: [note])
            Divider()
            Button("Delete Note", role: .destructive) { onDeleteNotes([note]) }
        } else if !chosenNotes.isEmpty, folders.isEmpty {
            moveMenu(for: chosenNotes)
            Divider()
            Button("Delete \(chosenNotes.count) Notes", role: .destructive) { onDeleteNotes(chosenNotes) }
        } else if !folders.isEmpty, chosenNotes.isEmpty {
            Button("Delete \(folders.count) Folders…", role: .destructive) { deleteTargets = folders }
        }
    }

    @ViewBuilder
    private func moveMenu(for chosen: [Note]) -> some View {
        Menu("Move to") {
            ForEach(visibleProjects, id: \.id) { project in
                Button(project.displayName) {
                    for note in chosen { move(note, to: project) }
                }
            }
        }
        .disabled(visibleProjects.isEmpty)
    }

    // MARK: - Actions

    private func openInNewWindow(_ item: MacSidebarItem) {
        switch item {
        case .folder(let id): openWindow(value: MacWindowTarget.folder(id))
        case .note(let id): openWindow(value: MacWindowTarget.note(id))
        case .calendar, .settings: break
        }
    }

    /// Delete with the sidebar focused (never while typing in a note). Folders ask first.
    private func deleteSelection() {
        let selection = navigation.sidebarSelection
        let chosenNotes = standalone.filter { selection.contains(.note($0.id)) }
        let folders = visibleProjects.filter { selection.contains(.folder($0.id)) }
        if !chosenNotes.isEmpty {
            onDeleteNotes(chosenNotes)
        } else if !folders.isEmpty, navigation.openNoteID == nil {
            deleteTargets = folders
        }
    }

    @discardableResult
    private func move(_ items: [MacNoteReference], to project: Project?) -> Bool {
        let ids = Set(items.map(\.id))
        let moving = visibleNotes.filter { ids.contains($0.id) && $0.projectID != project?.id }
        guard !moving.isEmpty else { return false }
        let results = moving.map { move($0, to: project) }
        return results.allSatisfy { $0 }
    }

    @discardableResult
    private func move(_ note: Note, to project: Project?) -> Bool {
        folderMutations.move(note, to: project, in: context) {
            navigation.noteMoved(note.id, to: project?.id)
        }
    }

    private func commitRename() {
        guard let project = renameTarget else { return }
        folderMutations.rename(project, to: renameText, in: context)
        renameTarget = nil
    }

    private var deleteTitle: String {
        if deleteTargets.count == 1, let project = deleteTargets.first {
            return "Delete “\(project.displayName)”?"
        }
        return "Delete \(deleteTargets.count) Folders?"
    }

    /// Folder rows go; their notes stay, as standalone notes (`RULES.md` §0a).
    private func commitDelete() {
        for project in deleteTargets {
            folderMutations.delete(project, in: context) { navigation.folderDeleted(project.id) }
        }
        deleteTargets = []
    }
}

// MARK: - Pieces

/// FOLDERS / NOTES, in the section's own colour — the iPhone library's labels — with its “+”.
private struct MacSidebarSectionHeader<Accessory: View>: View {
    let title: String
    let tint: Color
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: DSSpacing.s2) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.9)
                .textCase(.uppercase)
                .foregroundStyle(tint)
            Spacer(minLength: 0)
            accessory()
        }
        .accessibilityElement(children: .contain)
        .padding(.top, DSSpacing.s2)
        .padding(.bottom, 2)
    }
}

/// What an empty section offers instead of a grey sentence: the way to start one.
private struct MacSidebarStartRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let identifier: String
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(tint)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .opacity(hovering ? 1 : 0.85)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityIdentifier(identifier)
    }
}

/// A standalone note in the sidebar: its title, and one quiet line of what it says.
private struct MacSidebarNoteRow: View {
    let note: Note

    var body: some View {
        let summary = MacNoteSummary(note)
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(summary.title)
                    .lineLimit(1)
                if let excerpt = summary.excerpt {
                    Text(excerpt)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 2)
        } icon: {
            Image(systemName: "doc.text.fill")
                .foregroundStyle(MacTint.note)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Calendar and Settings, kept at the foot of the sidebar however long the library grows.
private struct MacSidebarPinnedRow: View {
    let title: String
    let symbol: String
    let tint: Color
    let isSelected: Bool
    let identifier: String
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                MacIconTile(symbol: symbol, tint: tint, size: 22, filled: isSelected)
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(Color.ds.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
            .background(
                isSelected ? Color.ds.selection : (hovering ? Color.ds.selection.opacity(0.45) : Color.clear),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}
