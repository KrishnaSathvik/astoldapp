import SwiftUI
import SwiftData

/// Library root for the unified product: Projects + Notes, with Search / New Note / Quick Voice.
///
/// Replaces the Home / Recent / All Notes dual-browser (`RULES.md` §0a). Voice, search, calendar,
/// settings, and the existing editor are preserved.
struct HomeView: View {
    @Environment(EditorSaveRegistry.self) private var editorSaves: EditorSaveRegistry?
    @Environment(\.modelContext) private var context

    private enum Route: Hashable {
        case folder(UUID)
        case editor(EditorRoute)
        case recentlyDeleted
    }
    @State private var path: [Route] = []
    private var editingRoute: EditorRoute? {
        get {
            guard case let .editor(route) = path.last else { return nil }
            return route
        }
        nonmutating set {
            if let newValue { path.append(.editor(newValue)) }
            else if case .editor = path.last { path.removeLast() }
        }
    }
    @State private var deletion = NoteDeletion()
    @State private var folderMutations = FolderMutations()
    @State private var searchQuery = ""
    @State private var showNewFolder = false
    @State private var showingCalendar = false
    @State private var showingProfile = false
    @State private var showingQuickVoice = false
    @State private var capturedNote: Note?
    @State private var recoveredRecording: RetainedVoiceRecording?
    /// Writing an earlier process could not save, offered one at a time (AT-006).
    @State private var unsavedWriting: [FailedSaveDraft] = []
    @State private var hasCheckedUnsavedWriting = false
    /// Captured when Quick Voice starts so async transcription still lands in the right project.
    @State private var quickVoiceProjectID: UUID?
    @State private var activeProjectID: UUID?
    private var openedFolderID: UUID? {
        path.compactMap { if case let .folder(id) = $0 { return id }; return nil }.first
    }
    @State private var openedFolderName = ""
    @State private var startNoteInFolder = false
    @Environment(AppLockModel.self) private var lock
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var recoveryDetent: PresentationDetent {
        if dynamicTypeSize.isAccessibilitySize { return .large }
        return dynamicTypeSize <= .large ? .height(280) : .medium
    }

    private var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack(path: $path) {
            libraryScreen
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case let .editor(editor):
                        EditorView(note: editor.note, onClose: { editingRoute = nil },
                                   origin: editor.origin, onDeleteNote: { delete($0) })
                    case let .folder(id):
                        FolderNotesPage(folderID: id, startWithNote: $startNoteInFolder,
                                        onSelect: { open($0, from: .folder(openedFolderName)) },
                                        onDelete: { delete($0) },
                                        onNewNote: { newNote(from: .folder(openedFolderName)) })
                    case .recentlyDeleted:
                        RecentlyDeletedPage()
                    }
                }
                .navigationDestination(isPresented: $showingCalendar) {
                    CalendarPage()
                }
                .navigationDestination(isPresented: $showingProfile) {
                    ProfileView(lock: lock)
                }
        }
        .onChange(of: openedFolderID) { _, id in
            if id == nil {
                openedFolderName = ""
                if editingRoute == nil { activeProjectID = nil }
            }
        }
        .environment(folderMutations)
        .safeAreaInset(edge: .top) {
            if folderMutations.hasFailure {
                SaveFailureBanner(message: folderMutations.failureMessage) { folderMutations.retry() }
            }
            if deletion.hasFailure {
                SaveFailureBanner(message: deletion.failureMessage) { deletion.retry(in: context) }
            }
        }
    }

    private func delete(_ note: Note) { delete([note]) }

    private func delete(_ notes: [Note]) {
        deletion.delete(notes, in: context) { [editorSaves] requested in
            requested.allSatisfy { editorSaves?.flushBeforeMutation($0.id).succeeded != false }
                ? requested : nil
        }
    }

    private var libraryScreen: some View {
        VStack(spacing: 0) {
            // The icon row is outside the list. A list inside a top safe-area inset scrolls
            // its rows over that row, so Folders and the notes were drawing through the icons.
            libraryHeader
                .padding(.horizontal, DSSpacing.s6)
                .padding(.top, DSSpacing.s2)
                .padding(.bottom, DSSpacing.s1)
                .frame(maxWidth: .infinity)
                .background(Color.ds.groupedCanvas)
            ZStack(alignment: .bottom) {
                if isSearching {
                    SearchResultsView(query: searchQuery) { open($0, from: .notes) }
                } else {
                    LibraryNotesList(
                        onSelect: { open($0, from: .notes) },
                        onDelete: { delete($0) },
                        onDeleteNotes: { delete($0) },
                        onOpenFolder: { project, startNote in
                            openFolder(project, startNote: startNote)
                        },
                        onOpenRecentlyDeleted: { path.append(.recentlyDeleted) },
                        activeProjectID: $activeProjectID
                    )
                    if deletion.pending != nil {
                        UndoBanner { deletion.undo(in: context) }
                            .padding(.bottom, DSSpacing.s4)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .background(Color.ds.groupedCanvas.ignoresSafeArea())
        // Match the editor: reserve room below the library instead of covering its header.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showingQuickVoice {
                QuickVoiceCaptureView(
                    onCaptured: { [projectID = quickVoiceProjectID] text, delivery in
                        captureQuickVoiceNote(text, delivery: delivery, projectID: projectID)
                    },
                    onClose: { showingQuickVoice = false }
                )
                .fixedSize()
                .padding(.vertical, DSSpacing.s4)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .onChange(of: showingQuickVoice) { _, showing in
            if !showing { openCapturedNote() }
        }
        // The system search field, as shipped in 1.2.0 — iOS places it at the bottom in Liquid Glass.
        .searchable(text: $searchQuery, prompt: "Search notes")
        // Home already owns its action row; an empty navigation bar adds a blank band above it.
        .toolbar(.hidden, for: .navigationBar)
        #if DEBUG
        .task {
            if let q = DebugLaunch.presetSearch {
                searchQuery = q
            }
            if DebugLaunch.openSeededFolder, openedFolderID == nil,
               let folder = try? context.fetch(FetchDescriptor<Project>()).first {
                // Exercise the same route without an XCTest runner or accessibility tap.
                openFolder(folder, startNote: false)
            }
            if DebugLaunch.openCalendar { showingCalendar = true }
            if DebugLaunch.openSettings { showingProfile = true }
            if DebugLaunch.openQuickVoice { showingQuickVoice = true }
            if DebugLaunch.openNewFolder { showNewFolder = true }
        }
        #endif
        .dsAnimation(DSMotion.standard, value: deletion.pending != nil)
        .sheet(isPresented: $showNewFolder) {
            NewFolderSheet { name in createFolder(named: name) }
        }
        .sheet(item: $recoveredRecording, onDismiss: openCapturedNote) { recording in
            RecoveredRecordingView(
                recording: recording,
                onTranscribed: { text, delivery in
                    captureQuickVoiceNote(text, delivery: delivery, projectID: nil)
                },
                onClose: { recoveredRecording = nil }
            )
            // B4: a short sheet at ordinary sizes; taller as text grows, and full height at accessibility
            // sizes, where 260 pt clipped the offer.
            .presentationDetents([recoveryDetent, .large])
        }
        .task { findRecoveredRecording() }
        .task { findUnsavedWriting() }
        .onChange(of: editingRoute) { _, route in
            if route == nil { findRecoveredRecording() }
        }
        // After the voice offer, never on top of it: one decision on screen at a time.
        .alert("Some writing wasn't saved",
               isPresented: Binding(get: { unsavedWriting.first != nil && recoveredRecording == nil },
                                    set: { _ in }),
               presenting: unsavedWriting.first) { draft in
            Button("Recover as New Note") { recoverUnsavedWriting(draft) }
            Button("Discard", role: .destructive) {
                FailedSaveRecovery.discard(draft, in: FileFailedSaveDrafts.forContext(context))
                unsavedWriting.removeFirst()
            }
            // Not deciding is not discarding: it is offered again next launch.
            Button("Not Now", role: .cancel) { unsavedWriting.removeAll() }
        } message: { draft in
            Text(Self.unsavedWritingMessage(for: draft))
        }
    }

    static func unsavedWritingMessage(for draft: FailedSaveDraft) -> String {
        let label = FailedSaveRecovery.label(for: draft)
        let what = label.isEmpty ? "a note" : "“\(label)”"
        return "As Told couldn't save changes to \(what) before it closed. They're still on this iPhone. Recovering them makes a new note and leaves the saved one as it is."
    }

    /// Once per launch, before anything is typed: drafts written by this process are its own editors'.
    private func findUnsavedWriting() {
        guard !hasCheckedUnsavedWriting else { return }
        hasCheckedUnsavedWriting = true
        unsavedWriting = FailedSaveRecovery.pending(in: FileFailedSaveDrafts.forContext(context), context: context)
    }

    private func recoverUnsavedWriting(_ draft: FailedSaveDraft) {
        if FailedSaveRecovery.recover(draft, in: FileFailedSaveDrafts.forContext(context), context: context) != nil {
            unsavedWriting.removeFirst()
        } else {
            // Saving the recovered note failed too. The draft stays on disk for the next launch;
            // asking again now would only fail again.
            unsavedWriting.removeAll()
        }
    }

    /// Drawn in the safe area, not the navigation bar. The bar flattens these glyphs to gray.
    private var libraryHeader: some View {
        // Each control is a 44-point target around a smaller glyph. The 8 points taken out of the
        // spacing, and the negative padding below, leave every glyph where it was drawn before.
        HStack(spacing: DSSpacing.s4) {
            // Profile keeps its soft terracotta plate (B3 decides the avatar); the style supplies the
            // 44-pt target and press feedback.
            Button { showingProfile = true } label: {
                Image(systemName: "person.fill")
                    .font(.title3.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background(Color.ds.iconProfile.opacity(0.14), in: Circle())
            }
            .buttonStyle(DSIconButtonStyle(tint: Color.ds.iconProfile))
            .accessibilityLabel("Profile")
            .accessibilityIdentifier("library-profile")
            Spacer(minLength: DSSpacing.s4)
            libraryHeaderButton("calendar", tint: Color.ds.iconCalendar, label: "Calendar") {
                showingCalendar = true
            }
            libraryHeaderButton("folder.badge.plus", tint: Color.ds.iconCompose, label: "New Folder",
                                 identifier: "library-new-project") {
                showNewFolder = true
            }
            libraryHeaderButton("square.and.pencil", tint: Color.ds.iconCompose, label: "New note") {
                newNote()
            }
            libraryHeaderButton("mic", tint: Color.ds.iconVoice, label: "New voice note",
                                 hint: "Starts recording straight away") {
                quickVoiceProjectID = activeProjectID
                showingQuickVoice = true
            }
        }
        // Five fixed targets share this row, so the glyphs stop growing before they collide.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.leading, -2)
        .padding(.trailing, -4)
        .padding(.vertical, -2)
    }

    private func libraryHeaderButton(
        _ systemImage: String,
        tint: Color,
        label: String,
        identifier: String? = nil,
        hint: String = "",
        action: @escaping () -> Void
    ) -> some View {
        // Function accents stay on these four glyphs only (RULES.md §4 accent policy).
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: DSLayout.headerGlyph, height: DSLayout.headerGlyph)
        }
        .buttonStyle(DSIconButtonStyle(tint: tint))
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .accessibilityIdentifier(identifier ?? label)
    }

    private func createFolder(named name: String) {
        folderMutations.create(name: name, in: context) { project in
            openFolder(project, startNote: true)
        }
    }

    private func findRecoveredRecording() {
        guard recoveredRecording == nil, !showingQuickVoice else { return }
        let store = UserDefaultsRetainedRecording()
        LaunchVoiceRecovery.runOnce(store: store)
        recoveredRecording = store.recoverable()
    }

    private func open(_ note: Note, from origin: EditorOrigin) {
        editingRoute = EditorRoute(note, from: origin)
    }

    private func openFolder(_ project: Project, startNote: Bool) {
        EditorTrace.open("folder route requested")
        activeProjectID = project.id
        openedFolderName = project.displayName
        startNoteInFolder = startNote
        path.append(.folder(project.id))
    }

    private func newNote(from origin: EditorOrigin = .notes) {
        EditorTrace.open("new note")
        let note = Note(projectID: activeProjectID)
        context.insert(note)
        EditorTrace.mark("draft created")
        open(note, from: origin)
        EditorTrace.mark("navigation requested")
    }

    private func captureQuickVoiceNote(_ transcript: String, delivery: TranscriptDelivery, projectID: UUID?) {
        guard let editorSaves else { return }
        delivery.deliver(transcript, projectID: projectID, context: context, saves: editorSaves)
        guard let note = delivery.note else { return }
        capturedNote = note
        quickVoiceProjectID = nil
    }

    private func openCapturedNote() {
        guard let note = capturedNote else { return }
        capturedNote = nil
        open(note, from: .notes)
    }
}
