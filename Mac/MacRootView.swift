import SwiftUI
import SwiftData

/// One As Told window: sidebar + workspace. No icon rail, no third notes column.
///
/// Every window has its own navigation, so a folder or note opened in a new window moves
/// independently. The library, the lock, the theme and sync are shared by all of them.
struct MacRootView: View {
    /// What this window opened on, for a window made by Open in New Window.
    var target: MacWindowTarget?

    @Environment(\.modelContext) private var context
    @Environment(EditorSaveRegistry.self) private var editorSaves: EditorSaveRegistry?
    @Environment(ThemeStore.self) private var themeStore
    @Environment(AppLockModel.self) private var lock

    @State private var navigation = MacNavigation()
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""
    /// Quick Voice, while open — carrying the folder that was active when it was asked for.
    @State private var quickVoice: MacQuickVoiceRequest?
    /// The one recording that outlived its capture, offered back once at launch.
    @State private var recovered: RetainedVoiceRecording?
    /// Writing an earlier process could not save, offered one at a time (AT-006).
    @State private var unsavedWriting: [FailedSaveDraft] = []
    /// Soft delete + a short Undo. After that the note stays in Recently Deleted for 30 days.
    @State private var deletion = NoteDeletion()
    @State private var folderMutations = FolderMutations()

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    private var showsSidebar: Bool {
        // Explicit menu destinations still need navigation, even before the first note.
        return navigation.destination != .empty || navigation.isSearchPresented
            || !userVisibleNotes(notes).isEmpty || projects.contains(where: \.isUserVisible)
    }

    var body: some View {
        Group {
        if lock.hasOpenedSinceLaunch {
        HStack(spacing: 0) {
            if showsSidebar {
                MacSidebarView(
                    navigation: navigation,
                    onNewFolder: beginNewFolder,
                    onNewNote: createNote(in:),
                    onNewVoiceNote: { startQuickVoice(in: nil) },
                    onDeleteNotes: delete
                )
                .frame(width: DSLayout.macSidebarWidth)
                Divider()
            }

            MacWorkspaceView(
                navigation: navigation,
                onNewNote: createNote(in:),
                onDeleteNotes: delete,
                onNoteGone: { navigation.noteRemoved($0) },
                onNewVoiceNote: { startQuickVoice(in: navigation.activeFolderID) },
                onNewFolder: beginNewFolder
            )
            // Match Home on iPhone: capture lives below the content, clear of the header.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let request = quickVoice {
                    MacQuickVoiceSheet(projectID: request.projectID,
                                       onCaptured: captureQuickVoiceNote,
                                       onClose: { quickVoice = nil })
                        .padding(.vertical, DSSpacing.s4)
                }
            }
            // The Window menu, Mission Control and accessibility all read this title.
            .navigationTitle(lock.contentIsProtected ? "As Told" : windowTitle)
            .toolbar(removing: .title)
        }
        } else {
            // Nothing protected is built until the first unlock of this launch.
            Color.ds.canvas
        }
        }
        .background(MacLockWindowGuard(isProtected: lock.contentIsProtected))
        .background(Color.ds.canvas.ignoresSafeArea())
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .frame(minWidth: 640, minHeight: 420)
        .preferredColorScheme(themeStore.colorScheme)
        // Monochrome controls: segmented pickers, switches and selection take the brand ink, not blue.
        .tint(Color.ds.accent)
        // No menu command may act on a library that is covered or locked.
        .focusedSceneValue(\.macWindowActions, lock.contentIsProtected ? nil : windowActions)
        .overlay(alignment: .bottom) {
            if deletion.pending != nil {
                UndoBanner(message: deletion.pendingNotes.count > 1
                           ? "\(deletion.pendingNotes.count) notes deleted" : "Note deleted") {
                    deletion.undo(in: context)
                }
                .frame(maxWidth: 420)
                .padding(.bottom, DSSpacing.s6)
            }
        }
        .animation(DSMotion.fast, value: deletion.pending?.id)
        .environment(folderMutations)
        .safeAreaInset(edge: .top) {
            if folderMutations.hasFailure {
                SaveFailureBanner(message: folderMutations.failureMessage) { folderMutations.retry() }
            }
            if deletion.hasFailure {
                SaveFailureBanner(message: deletion.failureMessage) { deletion.retry(in: context) }
            }
            if let editorSaves, editorSaves.hasDetachedFailures {
                SaveFailureBanner { editorSaves.retryDetached() }
            }
        }
        .protectedBehindLock(lock.contentIsProtected)
        .overlay {
            if lock.phase == .covered {
                PrivacyCover()
            } else if lock.phase == .locked {
                LockView(lock: lock) { Task { await lock.attemptUnlock() } }
            }
        }
        .animation(DSMotion.fast, value: lock.phase)
        .sheet(item: Binding(get: { lock.contentIsProtected ? nil : recovered }, set: { recovered = $0 })) { recording in
            MacRecoveredRecordingSheet(recording: recording,
                                       onTranscribed: { text, delivery in
                                           captureQuickVoiceNote(text, projectID: nil, delivery: delivery)
                                           recovered = nil
                                       },
                                       onClose: { recovered = nil })
        }
        // Behind the lock, and after the voice offer: one decision at a time.
        .alert("Some writing wasn't saved",
               isPresented: Binding(get: { !lock.contentIsProtected && recovered == nil && unsavedWriting.first != nil },
                                    set: { _ in }),
               presenting: unsavedWriting.first) { draft in
            Button("Recover as New Note") {
                if let note = FailedSaveRecovery.recover(draft, in: FileFailedSaveDrafts.forContext(context), context: context) {
                    unsavedWriting.removeFirst()
                    navigation.openNote(note.id, projectID: note.projectID)
                } else {
                    unsavedWriting.removeAll()
                }
            }
            Button("Discard", role: .destructive) {
                FailedSaveRecovery.discard(draft, in: FileFailedSaveDrafts.forContext(context))
                unsavedWriting.removeFirst()
            }
            Button("Not Now", role: .cancel) { unsavedWriting.removeAll() }
        } message: { draft in
            let label = FailedSaveRecovery.label(for: draft)
            Text("As Told couldn't save changes to \(label.isEmpty ? "a note" : "“\(label)”") before it closed. They're still on this Mac. Recovering them makes a new note and leaves the saved one as it is.")
        }
        .alert("New Folder", isPresented: $isCreatingFolder) {
            TextField("Name", text: $newFolderName)
                .accessibilityIdentifier("mac-new-folder-name")
            Button("Cancel", role: .cancel) {}
            Button("Create") { createFolder() }
                .keyboardShortcut(.defaultAction)
                .disabled(newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .task { await prepareWindow() }
        .onChange(of: navigation.destination) { _, destination in
            if destination == .empty { openLatestNoteIfNeeded() }
        }
        .onChange(of: userVisibleNotes(notes).first?.id) { _, _ in
            openLatestNoteIfNeeded()
        }
    }

    // MARK: - Location

    private var activeFolderName: String? {
        guard let id = navigation.activeFolderID else { return nil }
        return projects.first { $0.id == id }?.displayName
    }

    private func noteTitle(_ id: UUID) -> String {
        guard let note = notes.first(where: { $0.id == id }) else { return "Note" }
        return MacNoteSummary(note).title
    }

    /// The window's title, for the Window menu and Mission Control. Not drawn in the toolbar.
    private var windowTitle: String {
        switch navigation.destination {
        case .empty: return "As Told"
        case .folder: return activeFolderName ?? "Folder"
        case .calendar: return "Calendar"
        case .settings: return "Settings"
        case .recentlyDeleted: return "Recently Deleted"
        case .search: return "Search"
        case .note(let id, _): return noteTitle(id)
        }
    }

    // MARK: - Commands

    private var windowActions: MacWindowActions {
        MacWindowActions(
            newNote: { createNote(in: navigation.activeFolderID) },
            newVoiceNote: { startQuickVoice(in: navigation.activeFolderID) },
            newFolder: {
                navigation.endSearch()
                beginNewFolder()
            },
            deleteNote: deleteCurrentNote,
            canDeleteNote: navigation.openNoteID != nil,
            search: { navigation.isSearchPresented = true },
            showCalendar: { navigation.showCalendar() },
            showSettings: { navigation.showSettings() },
            back: { navigation.back() },
            canGoBack: navigation.canGoBack
        )
    }

    // MARK: - Lifecycle

    /// The newest note a person can see, opened in the folder it belongs to when it has one.
    /// An empty library stays on the start cards. A chosen folder, note, or other page is left alone.
    private func openLatestNoteIfNeeded() {
        guard navigation.destination == .empty else { return }
        guard let note = userVisibleNotes(notes).first else { return }
        let folder = projects.first { $0.id == note.projectID && $0.isUserVisible }?.id
        navigation.openNote(note.id, projectID: folder)
    }

    /// Opens this window on its target, and runs the once-per-launch work in the first window only.
    private func prepareWindow() async {
        switch target {
        case .folder(let id):
            navigation.showFolder(id)
        case .note(let id):
            let projectID = notes.first(where: { $0.id == id })?.projectID
            navigation.openNote(id, projectID: projects.contains { $0.id == projectID } ? projectID : nil)
        case nil:
            break
        }
        guard !MacLaunch.didRun else { return }
        MacLaunch.didRun = true
        #if DEBUG
        if let id = MacDebugSeed.applyIfNeeded(in: context) {
            let note = try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first
            navigation.openNote(id, projectID: note?.projectID)
        }
        MacDebugSeed.applyNavigation(to: navigation, in: context)
        if target == nil { MacDebugSeed.applyWindowSize() }
        #endif
        // Before any editor opens, so nothing this launch writes can be mistaken for a leftover.
        unsavedWriting = FailedSaveRecovery.pending(in: FileFailedSaveDrafts.forContext(context), context: context)
        openLatestNoteIfNeeded()
        let store = SwiftDataNoteStore(context: context)
        try? store.purgeDeleted()
        if editorSaves?.hasSessions != true { try? store.purgeEmptyDrafts() }
        sweepAndRecoverVoice()
        #if DEBUG
        // After the launch purges, which would otherwise remove the new, still-empty draft.
        if MacTestStore.typeThenQuit != nil {
            Task {
                for _ in 0..<40 {
                    try? await Task.sleep(for: .milliseconds(250))
                    if case .note = navigation.destination { NSLog("A3PROBE dest is note"); return }
                    NSLog("A3PROBE createNote")
                    createNote(in: nil)
                }
            }
        }
        #endif
        await lock.didBecomeActive()
    }

    /// Keep what a crash or quit left behind that still holds audio, sweep the rest, then offer one
    /// recording back (`RULES.md` §3, `InterruptedRecordingRecovery`). Recovery and the sweep run in every
    /// build; the offer only where voice exists, so nothing is ever sent from a build without voice.
    private func sweepAndRecoverVoice() {
        let store = MacVoiceFactory.retention()
        LaunchVoiceRecovery.runOnce(store: store)
        if MacTranscriptionConfig.isVoiceAvailable, let recoverable = store.recoverable() { recovered = recoverable }
        #if DEBUG
        if MacDebugVoice.autoStart == "quick" { startQuickVoice(in: navigation.activeFolderID) }
        #endif
    }

    // MARK: - Actions

    private func startQuickVoice(in projectID: UUID?) {
        guard MacTranscriptionConfig.isVoiceAvailable, quickVoice == nil, recovered == nil else { return }
        quickVoice = MacQuickVoiceRequest(projectID: projectID)
    }

    private func captureQuickVoiceNote(_ transcript: String, projectID: UUID?, delivery: TranscriptDelivery) {
        guard let editorSaves else { return }
        delivery.deliver(transcript, projectID: projectID, context: context, saves: editorSaves)
        guard let note = delivery.note else { return }
        navigation.noteCreated(note.id, projectID: note.projectID)
    }

    private func beginNewFolder() {
        newFolderName = ""
        isCreatingFolder = true
    }

    private func createFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        folderMutations.create(name: name, in: context) { project in navigation.folderCreated(project.id) }
    }

    /// `projectID` is the folder the writer asked for — the open folder, or none for a standalone note.
    private func createNote(in projectID: UUID?) {
        do {
            let note = try SwiftDataNoteStore(context: context).createDraft(projectID: projectID)
            navigation.noteCreated(note.id, projectID: projectID)
        } catch {}
    }

    /// Commit live buffers before deletion; leave only notes whose deletion was acknowledged.
    private func delete(_ chosen: [Note]) {
        let removed = deletion.delete(chosen, in: context) { [editorSaves, navigation, context] requested in
            guard requested.allSatisfy({ editorSaves?.flushBeforeMutation($0.id).succeeded != false }) else {
                return nil
            }
            return requested.filter { note in
                guard note.isEmptyDraft else { return true }
                let id = note.id
                if editorSaves?.hasActiveEditor(id) == true {
                    // Teardown owns empty-draft disposal and retains any failure for Retry.
                    navigation.noteRemoved(id)
                } else {
                    let session = editorSaves?.acquire(note, context: context)
                        ?? EditorSaveSession(note: note, context: context)
                    let outcome = session.discardIfEmpty()
                    editorSaves?.release(id) {}
                    if outcome.succeeded { navigation.noteRemoved(id) }
                }
                return false
            }
        }
        for id in removed { navigation.noteRemoved(id) }
    }

    private func deleteCurrentNote() {
        guard let id = navigation.openNoteID,
              let note = notes.first(where: { $0.id == id }) else { return }
        delete([note])
    }
}

/// Work done once per launch, however many windows open.
@MainActor
enum MacLaunch {
    static var didRun = false
}

/// One Quick Voice capture, identified so a second click while one is open cannot replace it.
struct MacQuickVoiceRequest: Identifiable {
    let id = UUID()
    let projectID: UUID?
}

// MARK: - Window commands

/// The key window's actions, for the menu bar. Each window publishes its own, so ⌘N, Delete and the
/// rest act on the window in front — never on every window at once.
struct MacWindowActions {
    var newNote: () -> Void
    var newVoiceNote: () -> Void
    var newFolder: () -> Void
    var deleteNote: () -> Void
    var canDeleteNote: Bool
    var search: () -> Void
    var showCalendar: () -> Void
    var showSettings: () -> Void
    var back: () -> Void
    var canGoBack: Bool
}

/// Takes an existing window's focus and presented surfaces out of reach while the library is protected.
@MainActor
extension View {
    /// `accessibilityHidden` does not reach the rows of a native `List`, so a list of notes leaves
    /// the window while locked. Its selection lives outside it, and comes back with it.
    @ViewBuilder
    func absentBehindLock(_ isProtected: Bool) -> some View {
        if isProtected { Color.clear } else { self }
    }
}

enum MacLockIsolation {
    static func apply(isProtected: Bool, to window: NSWindow) {
        // Sheets, alerts and popovers are separate windows, so the lock drawn in this one can't cover them.
        for surface in window.sheets + (window.childWindows ?? []) {
            surface.contentView?.isHidden = isProtected
            surface.alphaValue = isProtected ? 0 : 1
            surface.ignoresMouseEvents = isProtected
            if isProtected { surface.makeFirstResponder(nil) }
        }
        if isProtected { window.makeFirstResponder(nil) }
    }
}

private struct MacLockWindowGuard: NSViewRepresentable {
    var isProtected: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard let window = view.window else { return }
        MacLockIsolation.apply(isProtected: isProtected, to: window)
    }
}

struct MacWindowActionsKey: FocusedValueKey {
    typealias Value = MacWindowActions
}

extension FocusedValues {
    var macWindowActions: MacWindowActions? {
        get { self[MacWindowActionsKey.self] }
        set { self[MacWindowActionsKey.self] = newValue }
    }
}

struct MacLibraryCommands: Commands {
    var lock: AppLockModel
    @FocusedValue(\.macWindowActions) private var actions
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Note") {
                guard !lock.contentIsProtected else { return }
                if let actions { actions.newNote() } else { openWindow(id: MacScene.main) }
            }
            .keyboardShortcut("n", modifiers: .command)
            Button("New Voice Note") { actions?.newVoiceNote() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(actions == nil || !MacTranscriptionConfig.isVoiceAvailable)
            Button("New Folder") { actions?.newFolder() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(actions == nil)
            Divider()
            // No key equivalent: ⌘⌫ is "delete to start of line" in the editor, and a menu shortcut
            // would take it from someone mid-sentence. Delete in the focused sidebar list instead.
            Button("Delete Note") { actions?.deleteNote() }
                .disabled(!(actions?.canDeleteNote ?? false))
        }
        CommandGroup(after: .textEditing) {
            Button("Search…") { actions?.search() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(actions == nil)
        }
        CommandGroup(after: .sidebar) {
            Button("Back") { actions?.back() }
                .disabled(!(actions?.canGoBack ?? false))
            Button("Calendar") { actions?.showCalendar() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(actions == nil)
            Divider()
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { actions?.showSettings() }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(actions == nil)
            if MacForgetThisMac.isAvailable {
                Button("Forget This Mac for Voice…") { MacForgetThisMac.run() }
            }
        }
    }
}

enum MacScene {
    static let main = "main"
}
