import AppKit
import SwiftUI
import SwiftData

/// A note in the workspace. Only one window at a time writes a note: the first to open it edits it, and
/// any other window showing it says where it is open until that editor lets go (`MacEditorClaims`).
struct MacNoteEditorView: View {
    @Bindable var note: Note
    /// The list this note was opened from, shown as `‹ Learning` above the title.
    var backTitle: String? = nil
    var onBack: () -> Void = {}
    var onDeleteNote: (Note) -> Void

    @State private var token = UUID()
    @State private var hasClaim = false
    @State private var contentMounted = false
    @State private var window: NSWindow?
    private var claims: MacEditorClaims { .shared }

    var body: some View {
        let noteID = note.id
        Group {
            if hasClaim {
                MacNoteEditorContent(note: note, owningWindow: window, backTitle: backTitle, onBack: onBack,
                                     onDeleteNote: onDeleteNote) {
                    // After the editor's final save, so a window waiting on this note loads it saved.
                    claims.release(noteID, token: token)
                }
                .onAppear { contentMounted = true }
            } else if claims.isClaimedElsewhere(noteID, token: token) {
                MacNoteOpenElsewhere(note: note) { claims.showEditor(of: noteID) }
            } else {
                Color.ds.canvas
            }
        }
        .background(MacWindowReader { found in
            guard window !== found else { return }
            window = found
            if hasClaim { claims.claim(noteID, token: token, window: found) }
        })
        .onAppear { hasClaim = claims.claim(noteID, token: token, window: window) }
        .onChange(of: claims.isClaimedElsewhere(noteID, token: token)) { _, elsewhere in
            if !elsewhere, !hasClaim { hasClaim = claims.claim(noteID, token: token, window: window) }
        }
        .onDisappear {
            // A mounted content view releases only after its final flush. This fallback covers
            // a claim acquired just before navigation, before its content could appear.
            if !contentMounted { claims.release(noteID, token: token) }
        }
    }
}

/// What a second window shows for a note another window is writing.
private struct MacNoteOpenElsewhere: View {
    let note: Note
    var onShow: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.s3) {
            Image(systemName: "macwindow.on.rectangle")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Color.ds.textSecondary)
                .accessibilityHidden(true)
            Text("“\(MacNoteSummary(note).title)” is open in another window")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ds.textPrimary)
                .multilineTextAlignment(.center)
            Text("It can be edited in one window at a time, so nothing you type is written over.")
                .font(.system(size: 13))
                .foregroundStyle(Color.ds.textSecondary)
                .multilineTextAlignment(.center)
            Button("Show Window", action: onShow)
                .buttonStyle(MacQuietButtonStyle())
                .padding(.top, DSSpacing.s2)
        }
        .padding(DSSpacing.s8)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-note-open-elsewhere")
    }
}

/// Mac note editor: centered reading column + AppKit structured body (M3.3 / M3.5).
/// Storage semantics stay plain `title` + `body` — same document format as iPhone.
///
/// One editor per note: the workspace gives it `.id(note.id)`, so switching notes tears this view down
/// (flushing *its own* note) and builds a fresh one, rather than one view's text being saved into the
/// next note's record.
private struct MacNoteEditorContent: View {
    @Bindable var note: Note
    var owningWindow: NSWindow?
    var backTitle: String?
    var onBack: () -> Void
    var onDeleteNote: (Note) -> Void
    /// Called once the editor has made its final save and let the note go.
    var onClosed: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(AppLockModel.self) private var lock: AppLockModel?
    @Environment(SyncController.self) private var sync: SyncController?
    @Environment(EditorSaveRegistry.self) private var editorSaves: EditorSaveRegistry?
    @Environment(\.scenePhase) private var scenePhase
    @State private var saveSession: EditorSaveSession?
    @State private var hasSaveLease = false
    @State private var didFinish = false

    @State private var titleText: String = ""
    /// Bound only so a normalized paste can put the caret back after the pasted words (B7); while
    /// the title is typed into normally SwiftUI keeps it, and nothing here writes it.
    @State private var titleSelection: TextSelection?
    @State private var bodyText: String = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var editorActions = MacBodyEditorActions()
    @State private var styleTick = 0
    @State private var readingTable: MacReadingTable?
    /// The in-note capture, while there is one. It owns the note's writing surface until it ends.
    @State private var voice: VoiceCaptureModel?

    var body: some View {
        GeometryReader { geo in
            let gutter = geo.size.width < 640 ? DSSpacing.s6 : DSSpacing.s10
            let columnWidth = min(DSSpacing.readingColumn, max(280, geo.size.width - gutter * 2))

            HStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) {
                    if let backTitle {
                        MacBackLink(title: backTitle, action: onBack)
                            .padding(.leading, -8)
                            .padding(.bottom, DSSpacing.s4)
                    }
                    // Wraps at its full size at every window width (B6 checked: it never truncates).
                    // The iPhone's title rules apply (RULES.md §4, B5): Return moves on to the body
                    // and inserts nothing; a pasted line break becomes one space; a stored title
                    // that already holds a break is shown as it is.
                    TextField("Title", text: $titleText, selection: $titleSelection, axis: .vertical)
                        .font(.ds.pageTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                        .textFieldStyle(.plain)
                        .disabled(voice != nil)
                        .onSubmit { editorActions.focusBodyText() }
                        .onChange(of: titleText) { old, new in
                            let edit = NoteTitleRules.applyEdit(from: old, to: new)
                            if edit.text != new {
                                titleText = edit.text
                                if let caret = edit.caret,
                                   let point = edit.text.index(edit.text.startIndex, offsetBy: caret,
                                                               limitedBy: edit.text.endIndex) {
                                    titleSelection = TextSelection(insertionPoint: point)
                                }
                                if edit.movesToBody { editorActions.focusBodyText() }
                                return
                            }
                            scheduleSave()
                        }
                        .accessibilityIdentifier("mac-note-title")

                    HStack(alignment: .center, spacing: DSSpacing.s2) {
                        Text(note.updatedAt.formatted(date: .long, time: .shortened))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.ds.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        MacShareButton(
                            enabled: NoteSharePayload.make(title: titleText, body: bodyText) != nil,
                            payload: {
                                flushSave()
                                return NoteSharePayload.make(title: note.title, body: note.body)
                            }
                        )
                        .frame(width: 22, height: 22)
                        .help("Share")
                    }
                    .padding(.top, DSSpacing.s2)
                    .padding(.bottom, note.conflictOf == nil ? DSSpacing.s5 : DSSpacing.s3)

                    if note.conflictOf != nil {
                        ConflictCopyNotice(onKeepBoth: keepConflictCopy, onDeleteCopy: { onDeleteNote(note) })
                            .padding(.bottom, DSSpacing.s4)
                    }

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
                        isRecording: voice != nil,
                        onVoice: startVoice
                    )
                    .padding(.leading, -DSSpacing.s2)
                    .padding(.bottom, DSSpacing.s3)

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
                .padding(.top, backTitle == nil ? DSSpacing.s8 : DSSpacing.s5)
                // Room under the last line for the recording capsule, so it never sits on the words.
                .padding(.bottom, voice == nil ? DSSpacing.s6 : 96)
                .frame(width: columnWidth, alignment: .leading)
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.ds.canvas)
        .safeAreaInset(edge: .top) {
            if saveSession?.hasSaveFailure == true {
                SaveFailureBanner { flushSave() }
            }
        }
        // A compact capsule floating over the page: the note stays in view underneath.
        .overlay(alignment: .bottom) {
            if let voice {
                MacVoicePanel(model: voice, placement: .inNote) { self.voice = nil }
                    .padding(.bottom, DSSpacing.s6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(DSMotion.fast, value: voice == nil)
        .onAppear {
            didFinish = false
            if !hasSaveLease, let editorSaves {
                saveSession = editorSaves.acquire(note, context: context, existing: saveSession)
                hasSaveLease = true
            } else if saveSession == nil {
                saveSession = EditorSaveSession(note: note, context: context)
            }
            // Sync waits on this note while it is open, so nothing lands under the person typing.
            sync?.hold(noteID: note.id)
            loadFromNote()
            editorSaves?.registerFlush(for: note.id) { flushSave() }
            editorSaves?.registerTranscriptInsertion(for: note.id) { text, offset in
                guard !didFinish else { return .superseded }
                if let committed = editorActions.commitPendingEdits() { bodyText = committed }
                if !editorActions.insertTranscript(text, atUTF16: offset) {
                    bodyText = VoiceStructureParser.apply(text, into: bodyText, atUTF16: offset).0
                }
                return flushSave()
            }
            editorActions.onSelectionChange = { styleTick &+= 1 }
            editorActions.onOpenTable = { readingTable = MacReadingTable(table: $0) }
            editorActions.startVoice = startVoice
            MacEditorRegistry.shared.register(editorActions, for: note.id)
            #if DEBUG
            NSLog("A3PROBE editor appear hook=\(MacTestStore.typeThenQuit != nil) empty=\(bodyText.isEmpty)")
            if let text = MacTestStore.typeThenQuit, bodyText.isEmpty {
                bodyText = text                       // as a keystroke: onChange arms the autosave
                // Quit until it takes; the autosave is held off (below), so only the quit path can save.
                Task { @MainActor in
                    for _ in 0..<100 { NSApp.terminate(nil); try? await Task.sleep(for: .milliseconds(100)) }
                }
            }
            if MacDebugVoice.autoStart == "note" {
                Task { try? await Task.sleep(for: .milliseconds(600)); startVoice() }
            }
            #endif
        }
        .onChange(of: note.body) { _, newBody in
            if !didFinish, bodyText.isEmpty, !newBody.isEmpty { bodyText = newBody }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { flushSave() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { event in
            guard let closing = event.object as? NSWindow, closing === owningWindow else { return }
            finishEditing()
        }
        .onDisappear { finishEditing() }
        .sheet(item: $readingTable) { item in
            MacTableReaderView(table: item.table) { readingTable = nil }
        }
        .focusedSceneValue(\.macEditorActions, lock?.contentIsProtected == true ? nil : editorActions)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-note-editor")
    }

    /// AppKit window closure is not a reliable SwiftUI disappearance boundary. Both routes use
    /// one idempotent finish, before a different window can take over the note.
    private func finishEditing() {
        guard !didFinish else { return }
        let noteID = note.id
        let outcome = flushSave()
        didFinish = true
        MacEditorRegistry.shared.unregister(editorActions, for: noteID)
        // Leaving mid-recording finishes and transcribes; the transcript is still delivered to this
        // note after the editor is gone (`RULES.md` §2, `MacVoiceDelivery`).
        voice?.finishOnLeave()
        // A note waiting on its own transcript is not an empty draft yet.
        if voice == nil, outcome.succeeded { saveSession?.discardIfEmpty() }
        // Retain a failed session and sync hold before another window acquires the claim.
        if hasSaveLease, let editorSaves {
            editorSaves.release(noteID) { sync?.release(noteID: noteID) }
            hasSaveLease = false
        } else if saveSession?.hasUnsavedChanges != true {
            sync?.release(noteID: noteID)
        }
        onClosed()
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
        let folder = note.projectID
        let delivery = TranscriptDelivery()
        let saves = editorSaves ?? EditorSaveRegistry()
        let capture = VoiceCaptureModel(
            recorder: MacVoiceFactory.recorder(),
            service: MacTranscriptionConfig.makeService(),
            retention: MacVoiceFactory.retention(),
            // Carried so a recording recovered after this editor is gone can say, before it is
            // retried, that its transcript will arrive as a new note.
            origin: .note
        ) { text in
            delivery.deliver(text, to: note, atUTF16: anchor.offset, projectID: folder, context: context, saves: saves)
        }
        voice = capture
        Task {
            await capture.begin()
            #if DEBUG
            await MacDebugVoice.drive(capture)
            #endif
        }
    }

    /// Clears the conflict-copy marker only. Title and body stay exactly as they are.
    private func keepConflictCopy() {
        note.conflictOf = nil
        persist(force: true)
    }

    private func loadFromNote() {
        titleText = note.title ?? ""
        bodyText = note.body
    }

    private func scheduleSave() {
        guard !didFinish else { return }
        saveTask?.cancel()
        var delay = Duration.milliseconds(400)
        #if DEBUG
        // The quit check must show what the quit path saves, not what the autosave already saved.
        if MacTestStore.typeThenQuit != nil { delay = .seconds(60) }
        #endif
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            persist()
        }
    }

    /// Commits an open table cell first, so leaving the note never drops the cell being typed in.
    @discardableResult
    private func flushSave() -> EditorSaveOutcome {
        guard !didFinish else { return .unchanged }
        saveTask?.cancel()
        if let committed = editorActions.commitPendingEdits() { bodyText = committed }
        return persist()
    }

    /// Saves only a real change. Opening a note — or leaving it untouched — must not stamp it as
    /// edited, reorder it in every list, or send it to sync.
    @discardableResult
    private func persist(force: Bool = false) -> EditorSaveOutcome {
        guard !didFinish else { return .unchanged }
        let session = saveSession ?? EditorSaveSession(note: note, context: context)
        if saveSession == nil { saveSession = session }
        return MacNoteEditorPersistence.persist(session, titleText: titleText, bodyText: bodyText,
                                                force: force)
    }
}

/// The actual Mac save path. The baseline belongs to the session, not the already-mutated Note.
@MainActor
enum MacNoteEditorPersistence {
    @discardableResult
    static func persist(_ session: EditorSaveSession, titleText: String, bodyText: String,
                        force: Bool = false) -> EditorSaveOutcome {
        let originalTitle: String?
        if let baseline = session.baseline { originalTitle = baseline.title }
        else { originalTitle = session.initialTitle }
        let titleChanged = !titleText.utf8.elementsEqual((originalTitle ?? "").utf8)
        let newTitle = titleChanged ? storedTitle(titleText) : originalTitle
        return session.save(title: newTitle, body: bodyText, force: force)
    }
}
