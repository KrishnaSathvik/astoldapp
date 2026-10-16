import SwiftUI
import SwiftData

/// Two-panel Mac shell: sidebar + workspace. No icon rail, no third notes column.
struct MacRootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SyncController.self) private var sync
    @State private var themeStore = ThemeStore()
    @State private var selection: MacWorkspaceSelection = .notes
    @State private var selectedNoteID: UUID?
    @State private var activeProjectID: UUID?
    @State private var searchQuery = ""
    @State private var isSearchPresented = false
    /// Quick Voice, while open — carrying the project that was active when the microphone was clicked.
    @State private var quickVoice: MacQuickVoiceRequest?
    /// The one recording that outlived its capture, offered back once at launch.
    @State private var recovered: RetainedVoiceRecording?
    /// Soft delete + a short Undo, exactly as on iPhone (`RULES.md` §4, §5).
    @State private var deletion = NoteDeletion()

    var body: some View {
        NavigationSplitView {
            MacSidebarView(
                selection: $selection,
                selectedNoteID: $selectedNoteID,
                activeProjectID: $activeProjectID,
                searchQuery: $searchQuery,
                isSearchPresented: $isSearchPresented,
                onNewNote: createNote,
                onQuickVoice: startQuickVoice,
                onDeleteNote: deleteNote
            )
            .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 360)
        } detail: {
            MacWorkspaceView(
                selection: selection,
                selectedNoteID: $selectedNoteID,
                searchQuery: $searchQuery,
                isSearchPresented: $isSearchPresented,
                onNewNote: createNote,
                onDeleteNote: deleteNote
            )
        }
        .navigationSplitViewStyle(.balanced)
        .preferredColorScheme(themeStore.colorScheme)
        .environment(themeStore)
        .background(Color.ds.groupedCanvas)
        .onReceive(NotificationCenter.default.publisher(for: .asToldNewNote)) { _ in
            createNote()
        }
        .onReceive(NotificationCenter.default.publisher(for: .asToldDeleteNote)) { _ in
            deleteSelectedNote()
        }
        .overlay(alignment: .bottom) {
            if deletion.pending != nil {
                UndoBanner { deletion.undo(in: context) }
                    .frame(maxWidth: 420)
                    .padding(.bottom, DSSpacing.s6)
            }
        }
        .animation(DSMotion.fast, value: deletion.pending?.id)
        .onReceive(NotificationCenter.default.publisher(for: .asToldQuickVoice)) { _ in
            startQuickVoice()
        }
        .sheet(item: $quickVoice) { request in
            MacQuickVoiceSheet(projectID: request.projectID,
                               onCaptured: captureQuickVoiceNote,
                               onClose: { quickVoice = nil })
        }
        .sheet(item: $recovered) { recording in
            MacRecoveredRecordingSheet(recording: recording,
                                       onTranscribed: { text in
                                           captureQuickVoiceNote(text, projectID: nil)
                                           recovered = nil
                                       },
                                       onClose: { recovered = nil })
        }
        .onReceive(NotificationCenter.default.publisher(for: .asToldFocusSearch)) { _ in
            selection = .search
            isSearchPresented = true
            selectedNoteID = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .asToldOpenCalendar)) { _ in
            selection = .calendar
            isSearchPresented = false
            selectedNoteID = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await sync.resume() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .asToldOpenSettings)) { _ in
            selection = .settings
            isSearchPresented = false
            selectedNoteID = nil
        }
        .task {
            #if DEBUG
            if let id = MacDebugSeed.applyIfNeeded(in: context) {
                selectedNoteID = id
                selection = .notes
            }
            #endif
            let store = SwiftDataNoteStore(context: context)
            try? store.purgeDeleted()
            try? store.purgeEmptyDrafts()
            sweepAndRecoverVoice()
        }
    }

    /// Delete audio a crash or quit left behind — except the one recording a failed capture kept and the
    /// user can still retry, inside its 24 hours — then offer that one back (`RULES.md` §3,
    /// `docs/10-voice-v2.md` §13). The sweep runs in every build; the offer only where voice exists.
    private func sweepAndRecoverVoice() {
        let recoverable = MacVoiceFactory.retention().recoverable()
        AVAudioRecorderService.purgeAbandonedRecordings(keeping: recoverable.map { [$0] } ?? [])
        if MacTranscriptionConfig.isVoiceAvailable, let recoverable { recovered = recoverable }
        #if DEBUG
        if MacDebugVoice.autoStart == "quick" { startQuickVoice() }
        #endif
    }

    private func startQuickVoice() {
        guard MacTranscriptionConfig.isVoiceAvailable, quickVoice == nil, recovered == nil else { return }
        quickVoice = MacQuickVoiceRequest(projectID: activeProjectID)
    }

    private func captureQuickVoiceNote(_ transcript: String, projectID: UUID?) {
        guard let note = MacVoiceDelivery.createQuickVoiceNote(from: transcript,
                                                               projectID: projectID,
                                                               context: context) else { return }
        selectedNoteID = note.id
        selection = .notes
        isSearchPresented = false
    }

    /// Leaves the note first, so its editor saves and lets go, then soft-deletes it with Undo. An
    /// untouched empty draft has nothing to undo: leaving it is what discards it.
    private func deleteNote(_ note: Note) {
        if selectedNoteID == note.id { selectedNoteID = nil }
        guard !note.isEmptyDraft else {
            try? SwiftDataNoteStore(context: context).discardIfEmpty(note)
            return
        }
        deletion.delete(note, in: context)
    }

    private func deleteSelectedNote() {
        guard selection == .notes, let id = selectedNoteID,
              let note = try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first
        else { return }
        deleteNote(note)
    }

    private func createNote() {
        let store = SwiftDataNoteStore(context: context)
        do {
            let note = try store.createDraft(projectID: activeProjectID)
            selectedNoteID = note.id
            selection = .notes
            isSearchPresented = false
            searchQuery = ""
        } catch {}
    }
}

/// One Quick Voice capture, identified so a second click while one is open cannot replace it.
struct MacQuickVoiceRequest: Identifiable {
    let id = UUID()
    let projectID: UUID?
}

enum MacWorkspaceSelection: Hashable {
    case notes
    case calendar
    case settings
    case search
}
