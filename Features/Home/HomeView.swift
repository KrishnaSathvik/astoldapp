import SwiftUI
import SwiftData

/// Library root for the unified product: Projects + Notes, with Search / New Note / Quick Voice.
///
/// Replaces the Home / Recent / All Notes dual-browser (`RULES.md` §0a). Voice, search, calendar,
/// settings, and the existing editor are preserved.
struct HomeView: View {
    @Environment(\.modelContext) private var context

    @State private var editingRoute: EditorRoute?
    @State private var deletion = NoteDeletion()
    @State private var searchQuery = ""
    @State private var isSearchPresented = false
    @State private var showingCalendar = false
    @State private var showingProfile = false
    @State private var showingQuickVoice = false
    @State private var capturedNote: Note?
    @State private var recoveredRecording: RetainedVoiceRecording?
    /// Captured when Quick Voice starts so async transcription still lands in the right project.
    @State private var quickVoiceProjectID: UUID?
    @State private var activeProjectID: UUID?
    @FocusState private var searchFocused: Bool
    @Environment(AppLockModel.self) private var lock

    private var isSearching: Bool {
        isSearchPresented || !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            libraryScreen
                .navigationDestination(item: $editingRoute) { route in
                    EditorView(note: route.note, onClose: { editingRoute = nil },
                               origin: route.origin,
                               onDeleteNote: { deletion.delete($0, in: context) })
                }
                .navigationDestination(isPresented: $showingCalendar) {
                    CalendarPage()
                }
                .navigationDestination(isPresented: $showingProfile) {
                    ProfileView(lock: lock)
                }
        }
    }

    private var libraryScreen: some View {
        ZStack(alignment: .bottom) {
            Color.ds.groupedCanvas.ignoresSafeArea()
            if isSearching {
                searchScreen
            } else {
                LibraryNotesList(
                    onSelect: { open($0, from: .notes) },
                    onDelete: { deletion.delete($0, in: context) },
                    onNewNoteInProject: { project in
                        activeProjectID = project.id
                        newNote()
                    },
                    activeProjectID: $activeProjectID
                )
                if deletion.pending != nil {
                    UndoBanner { deletion.undo(in: context) }
                        .padding(.bottom, 56)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isSearching {
                LibraryBottomBar(
                    onCalendar: { showingCalendar = true },
                    onSettings: { showingProfile = true }
                )
            }
        }
        .navigationTitle("As Told")
        .navigationBarTitleDisplayMode(.large)
        #if DEBUG
        .task {
            if let q = DebugLaunch.presetSearch {
                searchQuery = q
                isSearchPresented = true
            }
            if DebugLaunch.openCalendar { showingCalendar = true }
            if DebugLaunch.openSettings { showingProfile = true }
            if DebugLaunch.openQuickVoice { showingQuickVoice = true }
        }
        #endif
        .animation(DSMotion.standard, value: deletion.pending != nil)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if isSearching {
                    Button("Cancel") {
                        searchQuery = ""
                        isSearchPresented = false
                        searchFocused = false
                    }
                    .accessibilityLabel("Cancel search")
                } else {
                    Button {
                        isSearchPresented = true
                        searchFocused = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Color.ds.textPrimary)
                    }
                    .accessibilityLabel("Search notes")

                    Button(action: newNote) {
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(Color.ds.iconCompose)
                    }
                    .accessibilityLabel("New note")

                    Button {
                        quickVoiceProjectID = activeProjectID
                        showingQuickVoice = true
                    } label: {
                        Image(systemName: "mic")
                            .foregroundStyle(Color.ds.iconVoice)
                    }
                    .accessibilityLabel("New voice note")
                    .accessibilityHint("Starts recording straight away")
                }
            }
        }
        .fullScreenCover(isPresented: $showingQuickVoice, onDismiss: openCapturedNote) {
            QuickVoiceCaptureView(
                onCaptured: captureQuickVoiceNote,
                onClose: { showingQuickVoice = false }
            )
        }
        .sheet(item: $recoveredRecording, onDismiss: openCapturedNote) { recording in
            RecoveredRecordingView(
                recording: recording,
                onTranscribed: captureQuickVoiceNote,
                onClose: { recoveredRecording = nil }
            )
            .presentationDetents([.height(260), .large])
        }
        .task { findRecoveredRecording() }
        .onChange(of: editingRoute) { _, route in
            if route == nil { findRecoveredRecording() }
        }
    }

    private var searchScreen: some View {
        VStack(spacing: 0) {
            HStack(spacing: DSSpacing.s3) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.ds.textTertiary)
                TextField("Search notes", text: $searchQuery)
                    .font(.ds.editorBody)
                    .foregroundStyle(Color.ds.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($searchFocused)
                    .submitLabel(.search)
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.vertical, DSSpacing.s3)
            .background(Color.ds.surface, in: RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous))
            .padding(.horizontal, DSSpacing.s4)
            .padding(.top, DSSpacing.s2)
            .padding(.bottom, DSSpacing.s3)

            if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Type to search titles and note content.")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, DSSpacing.s6)
            } else {
                SearchResultsView(query: searchQuery) { open($0, from: .notes) }
            }
        }
        .onAppear { searchFocused = true }
    }

    private func findRecoveredRecording() {
        guard recoveredRecording == nil, !showingQuickVoice else { return }
        recoveredRecording = UserDefaultsRetainedRecording().recoverable()
    }

    private func open(_ note: Note, from origin: EditorOrigin) {
        editingRoute = EditorRoute(note, from: origin)
    }

    private func newNote() {
        EditorTrace.open("new note")
        let note = Note(projectID: activeProjectID)
        context.insert(note)
        EditorTrace.mark("draft created")
        open(note, from: .notes)
        EditorTrace.mark("navigation requested")
    }

    private func captureQuickVoiceNote(_ transcript: String) {
        guard let note = QuickVoiceNote.make(from: transcript) else { return }
        // Destination captured at record start — survives navigation during transcription.
        note.projectID = quickVoiceProjectID
        context.insert(note)
        capturedNote = note
        quickVoiceProjectID = nil
    }

    private func openCapturedNote() {
        guard let note = capturedNote else { return }
        capturedNote = nil
        open(note, from: .notes)
    }
}
