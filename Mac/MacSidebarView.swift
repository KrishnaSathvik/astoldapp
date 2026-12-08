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

    /// Only counted: the pinned Recently Deleted row shows while something is in it.
    @Query(filter: #Predicate<Note> { $0.deletedAt != nil })
    private var deletedNotes: [Note]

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
                    case .calendar, .settings, .recentlyDeleted: return false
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
                    MacSidebarSectionHeader(title: "Folders") {
                        MacAddButton(symbol: "folder.badge.plus", tint: MacTint.compose,
                                     help: "New Folder (⇧⌘N)", identifier: "mac-new-folder",
                                     action: onNewFolder)
                    }
                    .selectionDisabled()

                    if visibleProjects.isEmpty {
                        MacSidebarStartRow(symbol: "folder.badge.plus", tint: MacTint.compose,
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
                    MacSidebarSectionHeader(title: "Notes") {
                        // These notes live outside folders. A voice note started here does too.
                        HStack(spacing: 4) {
                            MacAddButton(symbol: "mic", tint: MacTint.voice,
                                         help: MacTranscriptionConfig.isVoiceAvailable
                                             ? "New Voice Note"
                                             : MacTranscriptionConfig.unavailableHelp,
                                         identifier: "mac-new-voice-note",
                                         action: onNewVoiceNote)
                                .disabled(!MacTranscriptionConfig.isVoiceAvailable)
                            MacAddButton(symbol: "square.and.pencil", tint: MacTint.compose,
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
                        MacSidebarStartRow(symbol: "square.and.pencil", tint: MacTint.compose,
                                           title: "New Note", identifier: "mac-no-notes") {
                            onNewNote(nil)
                        }
                        .selectionDisabled()
                    }
                    ForEach(standalone, id: \.id) { note in
                        let selected = navigation.sidebarSelection.contains(.note(note.id))
                        MacSidebarNoteRow(note: note, isSelected: selected)
                            .listRowBackground(MacSelectionPlate(isSelected: selected))
                            .tag(MacSidebarItem.note(note.id))
                            .draggable(MacNoteReference(id: note.id))
                            .accessibilityIdentifier("mac-note-\(note.id.uuidString)")
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(MacSourceListChrome())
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
                // Moved out of Settings (2026-12-08). Only while it holds something, or while it is
                // open — restoring the last note must not pull the row out from under the page.
                let deletedCount = RecentlyDeleted.notes(deletedNotes).count
                if deletedCount > 0 || navigation.primarySelection == .recentlyDeleted {
                    MacSidebarPinnedRow(title: "Recently Deleted", symbol: "trash",
                                        tint: Color.ds.textSecondary,
                                        isSelected: navigation.primarySelection == .recentlyDeleted,
                                        identifier: "mac-open-recently-deleted",
                                        count: deletedCount) {
                        navigation.showRecentlyDeleted()
                    }
                }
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
                Rectangle().fill(Color.ds.separator).frame(height: DSLayout.hairline)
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
                .foregroundStyle(Color.ds.textSecondary)
                .accessibilityHidden(true)
            TextField("Search", text: $navigation.searchQuery)
                .textFieldStyle(.plain)
                .font(.body)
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
                        .foregroundStyle(Color.ds.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Clear Search")
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, DSSpacing.s2)
        .frame(height: 28)
        .background(Color.ds.selection.opacity(0.55), in: RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous))
        // The plain field draws no system ring, so the plate carries the keyboard focus (B6).
        .overlay {
            if searchFocused {
                RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
                    .strokeBorder(Color.ds.accent, lineWidth: DSInteraction.focusRingWidth)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search")
    }

    // MARK: - Rows

    private func folderRow(_ project: Project) -> some View {
        let selected = navigation.sidebarSelection.contains(.folder(project.id))
        let ink = selected ? Color.ds.onAccent : Color.ds.textPrimary
        return Label {
            Text(project.displayName)
                .foregroundStyle(ink)
                .lineLimit(1)
                .truncationMode(.tail)
        } icon: {
            // Neutral until selected: a folder row is content, not one of the four functions.
            Image(systemName: "folder")
                .foregroundStyle(selected ? Color.ds.onAccent : MacTint.folder)
        }
        .badge(count(in: project))
        .tag(MacSidebarItem.folder(project.id))
        .dropDestination(for: MacNoteReference.self) { items, _ in
            move(items, to: project)
        } isTargeted: { targeted in
            dropTarget = targeted ? project.id : (dropTarget == project.id ? nil : dropTarget)
        }
        .listRowBackground(folderRowPlate(selected: selected, dropping: dropTarget == project.id))
        .accessibilityIdentifier("mac-folder-\(project.id.uuidString)")
    }

    @ViewBuilder
    private func folderRowPlate(selected: Bool, dropping: Bool) -> some View {
        if dropping {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.ds.selection)
                .padding(.horizontal, DSSpacing.s2)
        } else {
            MacSelectionPlate(isSelected: selected)
        }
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
        case .calendar, .settings, .recentlyDeleted: break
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

/// Folders / Notes — the shared `DSSectionHeader` (neutral, sentence case, as on iPhone) — with the
/// section's “+” controls. Only those controls carry a function accent.
private struct MacSidebarSectionHeader<Accessory: View>: View {
    let title: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: DSSpacing.s2) {
            DSSectionHeader(title, spacing: .sidebar)
            Spacer(minLength: 0)
            accessory()
        }
        .accessibilityElement(children: .contain)
    }
}

/// What an empty section offers instead of a grey sentence: the way to start one. The glyph keeps
/// its Compose accent; the words are neutral ink (B6 — an accent never colours text).
private struct MacSidebarStartRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DSSpacing.s2) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.ds.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.vertical, DSSpacing.s1)
            .padding(.horizontal, DSSpacing.s1)
        }
        .buttonStyle(MacPlateButtonStyle(tint: Color.ds.textPrimary))
        .accessibilityIdentifier(identifier)
    }
}

/// A standalone note in the sidebar: its title, and one quiet line of what it says.
private struct MacSidebarNoteRow: View {
    let note: Note
    var isSelected = false

    var body: some View {
        let summary = MacNoteSummary(note)
        let ink = isSelected ? Color.ds.onAccent : Color.ds.textPrimary
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(summary.title)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                if let excerpt = summary.excerpt {
                    Text(excerpt)
                        .font(.ds.preview)
                        .foregroundStyle(isSelected ? Color.ds.onAccent.opacity(0.72) : Color.ds.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 2)
        } icon: {
            // Neutral until selected: a note row is content, not one of the four functions.
            Image(systemName: "doc.text")
                .foregroundStyle(isSelected ? Color.ds.onAccent : MacTint.note)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Calendar and Settings, kept at the foot of the sidebar however long the library grows.
///
/// B6: no tile. The glyph alone carries the function accent (sage Calendar, terracotta Settings);
/// selection is the neutral `selection` plate plus semibold text, the same as a selected list row.
private struct MacSidebarPinnedRow: View {
    let title: String
    let symbol: String
    let tint: Color
    let isSelected: Bool
    let identifier: String
    var count: Int? = nil
    var action: () -> Void

    @State private var hovering = false
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
        Button(action: action) {
            HStack(spacing: DSSpacing.s2) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(tint)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.body.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Color.ds.textPrimary)
                Spacer(minLength: 0)
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.textSecondary)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
            .background(isSelected ? Color.ds.selection : (hovering ? Color.ds.selection.opacity(0.5) : Color.clear),
                        in: shape)
            .overlay { if isFocused { shape.strokeBorder(Color.ds.accent, lineWidth: DSInteraction.focusRingWidth) } }
            .contentShape(shape)
        }
        .buttonStyle(MacRowPressStyle())
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(count.map { $0 == 1 ? "1 note" : "\($0) notes" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}
