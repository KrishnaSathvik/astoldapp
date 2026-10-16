import SwiftUI
import SwiftData

/// Mac note editor: centered reading column + AppKit structured body (M3.3 / M3.5).
/// Storage semantics stay plain `title` + `body` — same document format as iPhone.
///
/// One editor per note: the workspace gives it `.id(note.id)`, so switching notes tears this view down
/// (flushing *its own* note) and builds a fresh one, rather than one view's text being saved into the
/// next note's record.
struct MacNoteEditorView: View {
    @Bindable var note: Note
    var onDeleteNote: (Note) -> Void
    @Environment(\.modelContext) private var context
    @Environment(SyncController.self) private var sync: SyncController?

    @State private var titleText: String = ""
    @State private var bodyText: String = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var editorActions = MacBodyEditorActions()
    @State private var styleTick = 0
    @State private var readingTable: MacReadingTable?
    /// The in-note capture, while there is one. It owns the note's writing surface until it ends.
    @State private var voice: VoiceCaptureModel?

    var body: some View {
        GeometryReader { geo in
            let horizontalGutter = DSSpacing.s8 * 2
            let columnWidth = min(DSSpacing.readingColumn, max(320, geo.size.width - horizontalGutter))

            HStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Title", text: $titleText, axis: .vertical)
                        .font(.ds.editorTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                        .textFieldStyle(.plain)
                        .padding(.bottom, DSSpacing.s3)
                        .disabled(voice != nil)
                        .onChange(of: titleText) { _, _ in scheduleSave() }

                    Text(note.updatedAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.ds.dateLabel)
                        .foregroundStyle(Color.ds.textTertiary)
                        .padding(.bottom, note.conflictOf == nil ? DSSpacing.s6 : DSSpacing.s3)

                    if note.conflictOf != nil {
                        ConflictCopyNotice(onKeepBoth: keepConflictCopy, onDeleteCopy: { onDeleteNote(note) })
                            .padding(.bottom, DSSpacing.s4)
                    }

                    // While recording, the toolbar's place *is* the recording panel — voice is the other
                    // way to write, not a different screen arriving (the iPhone rule, RecordingPanel).
                    if let voice {
                        MacVoicePanel(model: voice, placement: .inNote) { self.voice = nil }
                            .padding(.bottom, DSSpacing.s4)
                    } else {
                        MacWritingToolbar(
                            current: {
                                _ = styleTick
                                return editorActions.current()
                            }(),
                            inCode: {
                                _ = styleTick
                                return editorActions.inCode()
                            }(),
                            onStyle: { style in
                                editorActions.apply(style)
                                styleTick &+= 1
                            },
                            voiceEnabled: MacTranscriptionConfig.isVoiceAvailable,
                            appendsToEnd: editorActions.voiceCaret() == nil,
                            onVoice: startVoice
                        )
                        .padding(.bottom, DSSpacing.s4)
                    }

                    MacBodyTextView(
                        text: $bodyText,
                        minHeight: 400,
                        actions: editorActions,
                        isEditable: voice == nil
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: bodyText) { _, _ in
                        scheduleSave()
                        styleTick &+= 1
                    }
                }
                .padding(.horizontal, DSSpacing.s6)
                .padding(.top, DSSpacing.s10)
                .padding(.bottom, DSSpacing.s8)
                .frame(width: columnWidth, alignment: .leading)
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.ds.canvas)
        .navigationTitle(displayTitle)
        #if os(macOS)
        .navigationSubtitle(note.updatedAt.formatted(date: .abbreviated, time: .omitted))
        #endif
        .onAppear {
            // Sync waits on this note while it is open, so nothing lands under the person typing.
            sync?.hold(noteID: note.id)
            loadFromNote()
            editorActions.onSelectionChange = { styleTick &+= 1 }
            editorActions.onOpenTable = { readingTable = MacReadingTable(table: $0) }
            editorActions.startVoice = startVoice
            MacEditorRegistry.shared.register(editorActions, for: note.id)
            #if DEBUG
            if MacDebugVoice.autoStart == "note" {
                Task { try? await Task.sleep(for: .milliseconds(600)); startVoice() }
            }
            #endif
        }
        .onChange(of: note.body) { _, newBody in
            if bodyText.isEmpty, !newBody.isEmpty { bodyText = newBody }
        }
        .onDisappear {
            flushSave()
            MacEditorRegistry.shared.unregister(editorActions, for: note.id)
            // Leaving mid-recording finishes and transcribes; the transcript is still delivered to this
            // note after the editor is gone (`RULES.md` §2, `MacVoiceDelivery`).
            voice?.finishOnLeave()
            // A note waiting on its own transcript is not an empty draft yet.
            if voice == nil { discardIfEmpty() }
            // After the final save, so a change that waited is merged against what was written.
            sync?.release(noteID: note.id)
        }
        .sheet(item: $readingTable) { item in
            MacTableReaderView(table: item.table) { readingTable = nil }
        }
        .focusedSceneValue(\.macEditorActions, editorActions)
        .accessibilityIdentifier("mac-note-editor")
    }

    /// Start in-note voice. Where the words will land is decided **now**, before recording: the body's
    /// caret if it is being edited, otherwise the end of the note (`docs/04-voice-transcription.md` §8).
    private func startVoice() {
        guard voice == nil, MacTranscriptionConfig.isVoiceAvailable else { return }
        // Commit an open table cell first, so the anchor is measured against the text as it stands.
        if let committed = editorActions.commitPendingEdits() { bodyText = committed }
        let anchor = MacVoiceAnchor.capture(noteID: note.id,
                                            caret: editorActions.voiceCaret(),
                                            body: bodyText)
        persist()
        let note = note
        let context = context
        let capture = VoiceCaptureModel(
            recorder: MacVoiceFactory.recorder(),
            service: MacTranscriptionConfig.makeService(),
            retention: MacVoiceFactory.retention(),
            // Carried so a recording recovered after this editor is gone can say, before it is
            // retried, that its transcript will arrive as a new note.
            origin: .note
        ) { text in
            MacVoiceDelivery.deliverKeepingWords(text, at: anchor, note: note, context: context)
        }
        voice = capture
        Task {
            await capture.begin()
            #if DEBUG
            await MacDebugVoice.drive(capture)
            #endif
        }
    }

    private var displayTitle: String {
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }

    /// Clears the conflict-copy marker only. Title and body stay exactly as they are.
    private func keepConflictCopy() {
        note.conflictOf = nil
        persist()
    }

    private func loadFromNote() {
        titleText = note.title ?? ""
        bodyText = note.body
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            persist()
        }
    }

    /// Commits an open table cell first, so leaving the note never drops the cell being typed in.
    private func flushSave() {
        saveTask?.cancel()
        if let committed = editorActions.commitPendingEdits() { bodyText = committed }
        persist()
    }

    private func persist() {
        let trimmedTitle = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        note.title = trimmedTitle.isEmpty ? nil : trimmedTitle
        note.body = bodyText
        let store = SwiftDataNoteStore(context: context)
        try? store.save(note)
    }

    private func discardIfEmpty() {
        let store = SwiftDataNoteStore(context: context)
        try? store.discardIfEmpty(note)
    }
}
