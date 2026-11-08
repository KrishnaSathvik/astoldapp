import SwiftUI
import SwiftData

/// Library root for the unified product: Projects + Notes, with Search / New Note / Quick Voice.
///
/// Replaces the Home / Recent / All Notes dual-browser (`RULES.md` §0a). Voice, search, calendar,
/// settings, and the existing editor are preserved.
struct HomeView: View {
    @Environment(EditorSaveRegistry.self) private var editorSaves: EditorSaveRegistry?
    @Environment(\.modelContext) private var context

    @State private var editingRoute: EditorRoute?
    @State private var deletion = NoteDeletion()
    @State private var searchQuery = ""
    @State private var showNewFolder = false
    @State private var showingCalendar = false
    @State private var showingProfile = false
    @State private var showingQuickVoice = false
    @State private var capturedNote: Note?
    @State private var recoveredRecording: RetainedVoiceRecording?
    /// Captured when Quick Voice starts so async transcription still lands in the right project.
    @State private var quickVoiceProjectID: UUID?
    @State private var activeProjectID: UUID?
    @State private var openedFolderID: UUID?
    @State private var openedFolderName = ""
    @State private var startNoteInFolder = false
    @Environment(AppLockModel.self) private var lock

    private var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            libraryScreen
                .navigationDestination(item: $editingRoute) { route in
                    EditorView(note: route.note, onClose: { editingRoute = nil },
                               origin: route.origin,
                               onDeleteNote: { delete($0) })
                }
                .navigationDestination(isPresented: $showingCalendar) {
                    CalendarPage()
                }
                .navigationDestination(isPresented: $showingProfile) {
                    ProfileView(lock: lock)
                }
                .navigationDestination(isPresented: folderIsOpen) {
                    if let id = openedFolderID {
                        FolderNotesPage(
                            folderID: id,
                            startWithNote: $startNoteInFolder,
                            onSelect: { open($0, from: .folder(openedFolderName)) },
                            onDelete: { delete($0) },
                            onNewNote: { newNote(from: .folder(openedFolderName)) }
                        )
                    }
                }
        }
        .safeAreaInset(edge: .top) {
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
            if DebugLaunch.openCalendar { showingCalendar = true }
            if DebugLaunch.openSettings { showingProfile = true }
            if DebugLaunch.openQuickVoice { showingQuickVoice = true }
        }
        #endif
        .animation(DSMotion.standard, value: deletion.pending != nil)
        .fullScreenCover(isPresented: $showNewFolder) {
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
            .presentationDetents([.height(260), .large])
        }
        .task { findRecoveredRecording() }
        .onChange(of: editingRoute) { _, route in
            if route == nil { findRecoveredRecording() }
        }
    }

    /// Drawn in the safe area, not the navigation bar. The bar flattens these glyphs to gray.
    private var libraryHeader: some View {
        HStack(spacing: DSSpacing.s6) {
            Button { showingProfile = true } label: {
                Image(systemName: "person.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.ds.iconProfile)
                    .frame(width: 40, height: 40)
                    .background(Color.ds.iconProfile.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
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
    }

    private func libraryHeaderButton(
        _ systemImage: String,
        tint: Color,
        label: String,
        identifier: String? = nil,
        hint: String = "",
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.medium))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .accessibilityIdentifier(identifier ?? label)
    }

    private func createFolder(named name: String) {
        guard let project = try? SwiftDataProjectStore(context: context).createProject(name: name) else { return }
        openFolder(project, startNote: true)
    }

    private func findRecoveredRecording() {
        guard recoveredRecording == nil, !showingQuickVoice else { return }
        recoveredRecording = UserDefaultsRetainedRecording().recoverable()
    }

    private func open(_ note: Note, from origin: EditorOrigin) {
        editingRoute = EditorRoute(note, from: origin)
    }

    private var folderIsOpen: Binding<Bool> {
        Binding(
            get: { openedFolderID != nil },
            set: { isShown in
                if !isShown {
                    openedFolderID = nil
                    openedFolderName = ""
                    if editingRoute == nil { activeProjectID = nil }
                }
            }
        )
    }

    private func openFolder(_ project: Project, startNote: Bool) {
        activeProjectID = project.id
        openedFolderName = project.displayName
        startNoteInFolder = startNote
        openedFolderID = project.id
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
